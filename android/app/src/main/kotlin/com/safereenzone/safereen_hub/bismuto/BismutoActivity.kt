package com.safereenzone.safereen_hub.bismuto

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Message
import android.os.PowerManager
import android.provider.Settings
import android.util.Base64
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.webkit.JavascriptInterface
import android.webkit.PermissionRequest
import android.webkit.RenderProcessGoneDetail
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import android.window.OnBackInvokedDispatcher
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.safereenzone.safereen_hub.R
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.atomic.AtomicInteger

/**
 * O Bismuto dentro do Safereen Zone: o próprio site do servidor da pessoa, com
 * câmera, microfone, tela, avisos, envio e download de arquivos. Links de fora
 * vão para o navegador. A conta e as chaves das conversas ficam só no WebView.
 *
 * Tem uma tarefa própria: voltar só minimiza, e a página continua recebendo
 * mensagens enquanto o [BismutoService] a mantém viva.
 */
class BismutoActivity : Activity() {
    private lateinit var home: Uri
    private lateinit var root: FrameLayout
    private lateinit var web: WebView
    private lateinit var loading: ProgressBar
    private lateinit var failure: View
    private val token = UUID.randomUUID().toString()
    private val script by lazy {
        assets.open("bismuto/bridge.js").bufferedReader().use { it.readText().trim() } + "('$token')"
    }
    private val downloads by lazy { BismutoDownloads(applicationContext) }

    private var failed = false
    private var inCall = false
    private var online = false
    private var visible = false
    private var screen: BismutoScreen? = null
    private var askingScreen = false
    private var askingNotices = false
    private var chooser: ValueCallback<Array<Uri>>? = null
    private var asking: PermissionRequest? = null
    private var fullscreen: View? = null
    private var fullscreenDone: WebChromeClient.CustomViewCallback? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val address = intent.getStringExtra(EXTRA_HOME)?.let(Uri::parse)
        if (address == null || !BismutoOrigin.allowed(address.scheme, address.host)) return finish()
        home = address
        BismutoNotices.home = address.toString()
        current = this
        try {
            buildScreen()
        } catch (_: Exception) {
            // WebView do sistema desativado ou atualizando.
            Toast.makeText(this, R.string.bismuto_no_webview, Toast.LENGTH_LONG).show()
            return finish()
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT) { back() }
        }
        load(intent.getStringExtra(EXTRA_PATH).orEmpty())
        askNoticesOnce()
    }

    /** O card ou uma notificação, com a tela já aberta. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val address = intent.getStringExtra(EXTRA_HOME)?.let(Uri::parse)
        val path = intent.getStringExtra(EXTRA_PATH).orEmpty()
        when {
            address == null || !BismutoOrigin.allowed(address.scheme, address.host) -> return
            !isHome(address) || failed || path.startsWith("/convite/") -> {
                home = address
                BismutoNotices.home = address.toString()
                load(path)
            }
            path.isNotEmpty() -> web.evaluateJavascript("window.__safereenGo?.(${JSONObject.quote(path)})", null)
        }
    }

    override fun onResume() {
        super.onResume()
        visible = true
        BismutoNotices.clear(this)
        if (online) {
            online = false
            service()
            askBatteryOnce()
        }
    }

    override fun onPause() {
        super.onPause()
        visible = false
        if (isFinishing || BismutoNotices.permission(this) != "granted") return
        // Só quem entrou e quer avisos fica ligado em segundo plano.
        web.evaluateJavascript(WANTS_NOTICES) { wants ->
            if (wants == "true" && !visible && !isDestroyed) {
                online = true
                service()
            }
        }
    }

    /** O que precisa continuar com o app minimizado. */
    private fun service(sharing: Boolean = screen != null, ready: ((Boolean) -> Unit)? = null) =
        BismutoService.set(this, BismutoService.State(inCall, sharing, online), ready)

    private fun load(path: String = "") {
        failed = false
        failure.visibility = View.GONE
        loading.visibility = View.VISIBLE
        web.loadUrl("${BismutoOrigin.of(home.scheme, home.host, home.port)}/${path.trimStart('/')}")
    }

    // ---------- tela ----------
    @SuppressLint("SetJavaScriptEnabled", "AddJavascriptInterface")
    private fun buildScreen() {
        val green = getColor(R.color.bismuto_background)
        root = FrameLayout(this).apply { setBackgroundColor(green) }
        web = WebView(this).apply {
            setBackgroundColor(green)
            settings.apply {
                javaScriptEnabled = true
                domStorageEnabled = true
                mediaPlaybackRequiresUserGesture = false // o som da chamada
                javaScriptCanOpenWindowsAutomatically = true
                setSupportMultipleWindows(true)
                allowFileAccess = false
                mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            }
            addJavascriptInterface(Bridge(), "SafereenBismuto")
            webViewClient = Client()
            webChromeClient = Chrome()
            setDownloadListener { url, _, _, _, _ -> outside(url) }
        }
        loading = ProgressBar(this)
        failure = failureView()
        root.addView(web, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        root.addView(loading, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT, Gravity.CENTER))
        root.addView(failure, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        setContentView(root)

        WindowCompat.setDecorFitsSystemWindows(window, false)
        @Suppress("DEPRECATION")
        window.statusBarColor = Color.TRANSPARENT
        @Suppress("DEPRECATION")
        window.navigationBarColor = Color.TRANSPARENT
        ViewCompat.setOnApplyWindowInsetsListener(root) { view, insets ->
            val space = insets.getInsets(
                WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.ime() or
                    WindowInsetsCompat.Type.displayCutout(),
            )
            if (fullscreen == null) view.setPadding(space.left, space.top, space.right, space.bottom)
            else view.setPadding(0, 0, 0, 0)
            WindowInsetsCompat.CONSUMED
        }
        bars().apply {
            isAppearanceLightStatusBars = false
            isAppearanceLightNavigationBars = false
        }
    }

    private fun bars() = WindowInsetsControllerCompat(window, root)

    private fun failureView(): View {
        val gap = (16 * resources.displayMetrics.density).toInt()
        fun text(id: Int, size: Float) = TextView(this).apply {
            setText(id)
            textSize = size
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, gap)
        }
        fun button(id: Int, action: () -> Unit) = Button(this).apply {
            setText(id)
            isAllCaps = false
            setOnClickListener { action() }
        }
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(gap * 2, gap, gap * 2, gap)
            setBackgroundColor(getColor(R.color.bismuto_background))
            isClickable = true // cobre a página
            visibility = View.GONE
            addView(text(R.string.bismuto_offline, 20f))
            addView(text(R.string.bismuto_offline_text, 15f))
            addView(button(R.string.bismuto_retry) { load() })
            addView(button(R.string.bismuto_change) {
                finish()
                onChangeAddress?.invoke()
            })
        }
    }

    private fun fail() {
        failed = true
        loading.visibility = View.GONE
        failure.visibility = View.VISIBLE
    }

    private fun isHome(url: Uri) =
        BismutoOrigin.of(url.scheme, url.host, url.port) == BismutoOrigin.of(home.scheme, home.host, home.port)

    /** Só páginas vão para o navegador: nunca outro tipo de link. */
    private fun outside(url: String) {
        val uri = Uri.parse(url)
        if (uri.scheme?.lowercase() !in setOf("http", "https")) return
        runCatching { startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE)) }
    }

    // ---------- voltar ----------
    @Suppress("OVERRIDE_DEPRECATION")
    override fun onBackPressed() = back()

    private fun back() {
        if (fullscreen != null) return web.webChromeClient!!.onHideCustomView()
        if (failed) return finish()
        // Janelinha aberta no site fecha primeiro, como no navegador.
        web.evaluateJavascript(CLOSE_DIALOG) { closed ->
            when {
                closed == "true" || isFinishing -> Unit
                web.canGoBack() -> web.goBack()
                // Fechar a tela derrubaria a chamada e os avisos.
                else -> moveTaskToBack(true)
            }
        }
    }

    // ---------- página ----------
    private inner class Client : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            if (!request.isForMainFrame || isHome(request.url)) return false
            outside(request.url.toString())
            return true
        }

        override fun onPageStarted(view: WebView, url: String, favicon: android.graphics.Bitmap?) = inject(url)

        override fun onPageFinished(view: WebView, url: String) {
            inject(url)
            if (!failed) loading.visibility = View.GONE
        }

        private fun inject(url: String) {
            if (isHome(Uri.parse(url))) web.evaluateJavascript(script, null)
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (request.isForMainFrame) fail()
        }

        // Túnel sem servidor (530) ou a página de sem internet do próprio site (503).
        override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
            if (request.isForMainFrame && response.statusCode >= 500) fail()
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            finish()
            return true
        }
    }

    private inner class Chrome : WebChromeClient() {
        /** window.open e links em nova aba: descobre o endereço e manda ao navegador. */
        override fun onCreateWindow(view: WebView, dialog: Boolean, gesture: Boolean, result: Message): Boolean {
            val probe = WebView(this@BismutoActivity)
            probe.webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                    outside(request.url.toString())
                    view.post { view.destroy() }
                    return true
                }
            }
            (result.obj as WebView.WebViewTransport).webView = probe
            result.sendToTarget()
            return true
        }

        override fun onPermissionRequest(request: PermissionRequest) {
            val wanted = request.resources.mapNotNull(PERMISSIONS::get)
            if (!isHome(request.origin) || wanted.isEmpty()) return request.deny()
            asking?.deny()
            asking = request
            val missing = wanted.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
            if (missing.isEmpty()) answer() else requestPermissions(missing.toTypedArray(), REQUEST_PERMISSION)
        }

        override fun onPermissionRequestCanceled(request: PermissionRequest) {
            if (asking == request) asking = null
        }

        override fun onShowFileChooser(
            view: WebView,
            callback: ValueCallback<Array<Uri>>,
            params: FileChooserParams,
        ): Boolean {
            chooser?.onReceiveValue(null)
            chooser = callback
            val pick = params.createIntent()
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, params.mode == FileChooserParams.MODE_OPEN_MULTIPLE)
            // Vários tipos ("image/*,video/*"): o createIntent só usa o primeiro.
            val types = params.acceptTypes.flatMap { it.split(',') }.map { it.trim() }.filter { '/' in it }
            if (types.size > 1) pick.setType("*/*").putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())
            return try {
                @Suppress("DEPRECATION")
                startActivityForResult(pick, REQUEST_FILES)
                true
            } catch (_: Exception) {
                chooser = null
                false
            }
        }

        override fun onShowCustomView(view: View, callback: CustomViewCallback) {
            if (fullscreen != null) return callback.onCustomViewHidden()
            fullscreen = view
            fullscreenDone = callback
            view.setBackgroundColor(Color.BLACK)
            root.addView(view, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            bars().apply {
                systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                hide(WindowInsetsCompat.Type.systemBars())
            }
            root.requestApplyInsets()
        }

        override fun onHideCustomView() {
            val view = fullscreen ?: return
            fullscreen = null
            root.removeView(view)
            bars().show(WindowInsetsCompat.Type.systemBars())
            root.requestApplyInsets()
            fullscreenDone?.onCustomViewHidden()
            fullscreenDone = null
        }
    }

    /** Entrega à página só o que o Android liberou. */
    private fun answer() {
        val request = asking ?: return
        asking = null
        val granted = request.resources.filter { resource ->
            PERMISSIONS[resource]?.let { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED } == true
        }
        if (granted.isEmpty()) return request.deny()
        request.grant(granted.toTypedArray())
        // Entrou só ouvindo e ligou o microfone depois: o serviço muda de tipo.
        if (inCall) BismutoService.set(this, BismutoService.state) { }
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == REQUEST_PERMISSION) answer()
        if (code == REQUEST_NOTICES) tellNotices()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_SCREEN) return shareScreen(resultCode, data)
        if (requestCode != REQUEST_FILES) return super.onActivityResult(requestCode, resultCode, data)
        val many = data?.clipData
        val files = when {
            resultCode != RESULT_OK -> null
            many != null -> Array(many.itemCount) { many.getItemAt(it).uri }
            else -> data?.data?.let { arrayOf(it) }
        }
        chooser?.onReceiveValue(files)
        chooser = null
    }

    override fun onDestroy() {
        screen?.stop()
        screen = null
        if (current === this) {
            current = null
            BismutoService.set(this, BismutoService.State())
        }
        chooser?.onReceiveValue(null)
        if (::web.isInitialized) {
            root.removeView(web)
            web.destroy()
        }
        super.onDestroy()
    }

    // ---------- avisos ----------
    private fun askNoticesOnce() {
        if (once("avisos") && BismutoNotices.permission(this) == "default") askNotices()
    }

    private fun askNotices() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && BismutoNotices.permission(this) == "default") {
            askingNotices = true
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTICES)
        } else {
            tellNotices()
        }
    }

    private fun tellNotices() {
        askingNotices = false
        web.evaluateJavascript("window.__safereenNotices?.('${BismutoNotices.permission(this)}')", null)
    }

    /** Sem isso, o Android corta a internet com a tela apagada por muito tempo. */
    @SuppressLint("BatteryLife")
    private fun askBatteryOnce() {
        if (getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)) return
        if (inCall || !once("bateria")) return
        runCatching {
            startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.fromParts("package", packageName, null)),
            )
        }
    }

    private fun once(key: String): Boolean {
        val prefs = getSharedPreferences("bismuto", MODE_PRIVATE)
        if (prefs.getBoolean(key, false)) return false
        prefs.edit().putBoolean(key, true).apply()
        return true
    }

    // ---------- transmitir a tela ----------
    private fun askScreen() {
        if (screen != null || askingScreen) return tellScreen("denied")
        askingScreen = true
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(
                getSystemService(MediaProjectionManager::class.java).createScreenCaptureIntent(),
                REQUEST_SCREEN,
            )
        } catch (_: Exception) {
            askingScreen = false
            tellScreen("denied")
        }
    }

    private fun shareScreen(result: Int, data: Intent?) {
        askingScreen = false
        if (result != RESULT_OK || data == null) return tellScreen("denied")
        service(sharing = true) { ready ->
            val projection = if (!ready) null else runCatching {
                getSystemService(MediaProjectionManager::class.java).getMediaProjection(result, data)
            }.getOrNull()
            if (projection == null) {
                service()
                return@service tellScreen("denied")
            }
            screen = BismutoScreen(applicationContext, projection, Frames()::send) {
                runOnUiThread {
                    tellScreen("end")
                    endScreen()
                }
            }.also { it.start() }
        }
    }

    private fun endScreen() {
        val open = screen ?: return
        screen = null
        open.stop()
        service()
    }

    private fun tellScreen(what: String) {
        if (!isDestroyed) web.evaluateJavascript("window.__safereenScreen?.('$what')", null)
    }

    /** Manda os quadros à página. Se ela atrasa, pula até o próximo completo. */
    private inner class Frames {
        private val waiting = AtomicInteger()
        private var skipping = false

        fun send(key: Boolean, time: Long, codec: String, data: ByteArray) {
            if (skipping && !key) return
            if (waiting.get() > MAX_WAITING) {
                skipping = true
                screen?.key()
                return
            }
            skipping = false
            waiting.incrementAndGet()
            val text = Base64.encodeToString(data, Base64.NO_WRAP)
            runOnUiThread {
                if (isDestroyed) return@runOnUiThread
                web.evaluateJavascript("window.__safereenFrame?.($key,$time,'$codec','$text')") { waiting.decrementAndGet() }
            }
        }
    }

    /** Chamada pela página, fora da thread da tela. */
    private inner class Bridge {
        @JavascriptInterface
        fun call(key: String, on: Boolean) {
            if (key != token) return
            runOnUiThread {
                if (isDestroyed || inCall == on) return@runOnUiThread
                inCall = on
                service()
            }
        }

        @JavascriptInterface
        fun screenStart(key: String) {
            if (key == token) runOnUiThread { if (!isDestroyed) askScreen() }
        }

        @JavascriptInterface
        fun screenStop(key: String) {
            if (key == token) runOnUiThread { endScreen() }
        }

        @JavascriptInterface
        fun screenKey(key: String) {
            if (key == token) runOnUiThread { screen?.key() }
        }

        @JavascriptInterface
        fun noticePermission(key: String): String =
            if (key == token) BismutoNotices.permission(this@BismutoActivity) else "denied"

        @JavascriptInterface
        fun noticeAsk(key: String) {
            if (key == token) runOnUiThread { if (!isDestroyed && !askingNotices) askNotices() }
        }

        @JavascriptInterface
        fun notice(key: String, tag: String, title: String, text: String, icon: String, path: String, silent: Boolean) {
            if (key == token) BismutoNotices.show(applicationContext, tag, title, text, icon, path, silent)
        }

        @JavascriptInterface
        fun noticeClose(key: String, tag: String) {
            if (key == token) BismutoNotices.close(applicationContext, tag)
        }

        @JavascriptInterface
        fun saveStart(key: String, name: String, type: String): Boolean {
            if (key != token) return false
            return downloads.start(name, type).also { if (!it) toast(R.string.bismuto_save_failed) }
        }

        @JavascriptInterface
        fun savePart(key: String, base64: String): Boolean = key == token && downloads.part(base64)

        @JavascriptInterface
        fun saveEnd(key: String, done: Boolean) {
            if (key != token) return
            toast(if (downloads.end(done)) R.string.bismuto_saved else R.string.bismuto_save_failed)
        }

        private fun toast(id: Int) = runOnUiThread {
            Toast.makeText(this@BismutoActivity, id, Toast.LENGTH_SHORT).show()
        }
    }

    companion object {
        const val EXTRA_HOME = "home"
        const val EXTRA_PATH = "path"

        /** Pedido na tela de erro; quem escuta é o Flutter. */
        var onChangeAddress: (() -> Unit)? = null
        private var current: BismutoActivity? = null

        /** Quadros a caminho da página antes de começar a pular. */
        private const val MAX_WAITING = 15
        private const val REQUEST_FILES = 1
        private const val REQUEST_PERMISSION = 2
        private const val REQUEST_SCREEN = 3
        private const val REQUEST_NOTICES = 4
        private val PERMISSIONS = mapOf(
            PermissionRequest.RESOURCE_AUDIO_CAPTURE to Manifest.permission.RECORD_AUDIO,
            PermissionRequest.RESOURCE_VIDEO_CAPTURE to Manifest.permission.CAMERA,
        )
        private const val WANTS_NOTICES =
            "(() => { try { return !!S.me && S.cfg.notify !== false; } catch { return false; } })()"
        private const val CLOSE_DIALOG =
            "(() => { const d = [...document.querySelectorAll('dialog[open]')].pop(); if (!d) return false;" +
                " if (d.dispatchEvent(new Event('cancel', { cancelable: true }))) d.close(); return true; })()"
    }
}
