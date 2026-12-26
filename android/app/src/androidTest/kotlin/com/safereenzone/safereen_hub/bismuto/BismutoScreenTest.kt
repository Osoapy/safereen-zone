package com.safereenzone.safereen_hub.bismuto

import android.app.ActivityManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.net.InetAddress
import java.net.ServerSocket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** A tela do Bismuto com uma página de mentira servida no próprio aparelho. */
@RunWith(AndroidJUnit4::class)
class BismutoScreenTest {
    private val tools = InstrumentationRegistry.getInstrumentation()
    private val context: Context = tools.targetContext
    private lateinit var server: ServerSocket
    private lateinit var screen: BismutoActivity

    @Before
    fun open() {
        server = ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"))
        thread(isDaemon = true) {
            while (!server.isClosed) runCatching {
                server.accept().use { client ->
                    client.getInputStream().bufferedReader().readLine()
                    val body = PAGE.toByteArray()
                    client.getOutputStream().apply {
                        write("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: ${body.size}\r\nConnection: close\r\n\r\n".toByteArray())
                        write(body)
                        flush()
                    }
                }
            }
        }
        start("http://127.0.0.1:${server.localPort}")
    }

    @After
    fun close() {
        tools.runOnMainSync { screen.finish() }
        server.close()
    }

    private fun start(home: String) {
        screen = tools.startActivitySync(
            Intent(context, BismutoActivity::class.java)
                .putExtra(BismutoActivity.EXTRA_HOME, home)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        ) as BismutoActivity
    }

    private fun find(view: View): WebView? = when (view) {
        is WebView -> view
        is ViewGroup -> (0 until view.childCount).firstNotNullOfOrNull { find(view.getChildAt(it)) }
        else -> null
    }

    private fun js(code: String): String {
        var value = ""
        val done = CountDownLatch(1)
        tools.runOnMainSync {
            find(screen.window.decorView)!!.evaluateJavascript(code) { value = it; done.countDown() }
        }
        assertTrue(done.await(10, TimeUnit.SECONDS))
        return value
    }

    private fun waitFor(what: String, test: () -> Boolean) {
        val limit = System.currentTimeMillis() + 15_000
        while (!test()) {
            assertTrue("esperando: $what", System.currentTimeMillis() < limit)
            Thread.sleep(200)
        }
    }

    @Suppress("DEPRECATION")
    private fun callService() = context.getSystemService(ActivityManager::class.java)
        .getRunningServices(50).any { it.service.className == BismutoService::class.java.name && it.foreground }

    @Test
    fun chamadaLigaEDesligaOServico() {
        waitFor("ponte") { js("window.__safereen === true && !!document.getElementById('call')") == "true" }
        js("document.getElementById('call').classList.remove('hidden')")
        waitFor("serviço ligado") { callService() }
        js("document.getElementById('call').classList.add('hidden')")
        waitFor("serviço desligado") { !callService() }
    }

    @Test
    fun voltarFechaAJanelinhaAntesDaTela() {
        waitFor("ponte") { js("window.__safereen === true && !!document.querySelector('dialog')") == "true" }
        js("document.querySelector('dialog').showModal()")
        tools.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        waitFor("janelinha fechada") { js("document.querySelector('dialog').open") == "false" }
        assertEquals(false, screen.isFinishing)
        // Na página inicial, voltar só minimiza: os avisos continuam.
        tools.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        waitFor("minimizado") { !screen.hasWindowFocus() }
        assertEquals(false, screen.isFinishing || screen.isDestroyed)
    }

    private fun shell(command: String) = tools.uiAutomation.executeShellCommand(command).use { out ->
        android.os.ParcelFileDescriptor.AutoCloseInputStream(out).bufferedReader().readText()
    }

    private fun notices() = context.getSystemService(NotificationManager::class.java)
        .activeNotifications.filter { it.tag?.startsWith("bismuto:") == true }

    @Test
    fun avisoViraNotificacaoComOAppMinimizado() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            tools.uiAutomation.grantRuntimePermission(context.packageName, "android.permission.POST_NOTIFICATIONS")
        }
        waitFor("ponte") { js("window.__safereen === true") == "true" }
        assertEquals("\"granted\"", js("Notification.permission"))
        shell("input keyevent KEYCODE_HOME")
        waitFor("serviço de espera") { callService() }
        js("new Notification('Ana', { body: 'oi', tag: 'c1', data: { path: '/conversas/c1' } })")
        waitFor("notificação") { notices().size == 1 }
        assertEquals("Ana", notices()[0].notification.extras.getString("android.title"))
        // Tocar volta à mesma página, no lugar certo.
        js("navigator.serviceWorker.addEventListener('message', (e) => { window.went = e.data.path })")
        notices()[0].notification.contentIntent.send()
        waitFor("página da conversa") { js("window.went") == "\"/conversas/c1\"" }
        waitFor("avisos limpos") { notices().isEmpty() }
        waitFor("serviço parado") { !callService() }
    }

    @Test
    fun telaChegaNaChamadaMesmoMinimizado() {
        shell("appops set ${context.packageName} PROJECT_MEDIA allow")
        waitFor("ponte") { js("window.__safereen === true && !!navigator.mediaDevices.getDisplayMedia") == "true" }
        js(CALL)
        waitFor("vídeo do outro lado") { js("window.frames_ > 5").also { js("count()") } == "true" }
        shell("input keyevent KEYCODE_HOME")
        waitFor("minimizado") { !screen.hasWindowFocus() }
        Thread.sleep(1500)
        js("count()")
        Thread.sleep(500)
        val before = js("window.frames_").toInt()
        waitFor("vídeo com o app minimizado") { js("count()"); js("window.frames_").toInt() > before + 10 }
        js("window.stream_.getTracks()[0].stop()")
        waitFor("transmissão parada") { !BismutoService.state.screen }
    }

    private companion object {
        const val PAGE = "<!doctype html><title>Bismuto</title><div id=gate></div>" +
            "<section id=call class='call hidden'></section><dialog>oi</dialog>" +
            "<script>S = { me: { id: 1 }, cfg: {} }</script>"

        /** Uma chamada de verdade (WebRTC) da página com ela mesma. */
        const val CALL = """(async () => {
            window.frames_ = 0;
            const a = new RTCPeerConnection(), b = new RTCPeerConnection();
            a.onicecandidate = (e) => e.candidate && b.addIceCandidate(e.candidate);
            b.onicecandidate = (e) => e.candidate && a.addIceCandidate(e.candidate);
            window.count = async () => { for (const r of (await b.getStats()).values()) if (r.type === 'inbound-rtp') window.frames_ = r.framesDecoded || 0; };
            window.stream_ = await navigator.mediaDevices.getDisplayMedia({ video: true });
            a.addTrack(stream_.getTracks()[0], stream_);
            await a.setLocalDescription(); await b.setRemoteDescription(a.localDescription);
            await b.setLocalDescription(); await a.setRemoteDescription(b.localDescription);
        })()"""
    }
}
