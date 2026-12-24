package com.safereenzone.safereen_hub.keyboard

import java.text.Normalizer
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.min

/**
 * Corretor do teclado, sem nada de Android (testado em SpellerTest).
 *
 * [words] vem da mais usada para a menos usada. A correção é a palavra de
 * menor custo, somando a distância até o que foi digitado (teclas vizinhas,
 * letras trocadas de ordem e sons parecidos custam pouco; acento quase nada)
 * e o quanto ela é rara.
 */
class Speller(
    val language: String,
    words: List<String>,
    /** Palavras de outro idioma: não são erro, mas também não são sugeridas. */
    private val foreign: Set<String> = emptySet(),
) {
    /**
     * [correction]: o que entra no lugar ao apertar espaço (null = nada).
     * [suggestions]: até três opções, da melhor para a pior, sem a digitada.
     */
    class Result(
        val typed: String,
        val known: Boolean,
        val correction: String?,
        val suggestions: List<String>,
    )

    private val fixes = Slang.fixes[language].orEmpty()
    private val list = (words + fixes.values.filter { ' ' !in it }).distinct().toTypedArray()
    private val folded = Array(list.size) { fold(list[it].lowercase()) }
    private val index = HashMap<String, Int>(list.size * 2)

    /** Primeira palavra de cada forma sem acento e a próxima com a mesma forma. */
    private val firstOf = HashMap<String, Int>(list.size * 2)
    private val nextOf = IntArray(list.size) { -1 }
    private val byLength: Array<IntArray>

    /** Letras presentes em cada palavra (um bit por letra), para descartar rápido. */
    private val letters = IntArray(list.size) { letterBits(folded[it]) }
    private val swaps = swapCosts(keyPositions(language))

    init {
        val lengths = Array(MAX_LENGTH + 3) { ArrayList<Int>() }
        for (i in list.indices) {
            index.putIfAbsent(list[i].lowercase(), i)
            if (folded[i].length < lengths.size) lengths[folded[i].length] += i
        }
        for (i in list.indices.reversed()) {
            nextOf[i] = firstOf[folded[i]] ?: -1
            firstOf[folded[i]] = i
        }
        byLength = Array(lengths.size) { lengths[it].toIntArray() }
    }

    fun isKnown(word: String, personal: Set<String> = emptySet()): Boolean {
        val lower = word.lowercase().replace('’', '\'')
        if (lower in fixes) return false
        if (lower.length == 1 || lower in index || lower in personal || Slang.accepts(lower)) return true
        // "video" existe em inglês, mas aqui é vídeo sem acento.
        if (lower in foreign && fold(lower) !in firstOf) return true
        // "mother's", "d'água": vale se as partes valem.
        val cut = lower.indexOf('\'')
        return cut > 0 && lower.substring(0, cut).let { it in index || it == "d" }
    }

    /**
     * [firstWord]: começo de frase, onde a maiúscula não quer dizer nome.
     * [personal]: palavras que a pessoa ensinou, em minúsculas.
     */
    fun check(typed: String, firstWord: Boolean, personal: Set<String> = emptySet()): Result {
        val lower = typed.lowercase().replace('’', '\'')
        if (lower.length > MAX_LENGTH || lower.isEmpty()) return Result(typed, true, null, emptyList())
        fixes[lower]?.takeIf { lower !in personal }?.let { fix ->
            val out = matchCase(typed, fix)
            if (out == typed) return Result(typed, true, null, emptyList())
            return Result(typed, false, out, listOf(out))
        }

        val known = isKnown(lower, personal)
        val base = fold(lower)
        val found = LinkedHashSet<String>()
        var correction: String? = null

        // Mesmas letras com outro acento: "nao" → não; "esta" sugere está.
        var i = firstOf[base] ?: -1
        while (i >= 0) {
            if (!list[i].equals(lower, ignoreCase = true)) found += list[i]
            i = nextOf[i]
        }
        // Nome próprio ou sigla: acento pode, trocar letras não.
        val name = typed[0].isUpperCase() && (!firstWord || (typed.length > 1 && typed[1].isUpperCase()))
        if (!known) {
            correction = found.firstOrNull()
            val near = nearest(lower, base)
            if (correction == null && !name) {
                correction = near.firstOrNull()?.takeIf { it.fixes(base.length) }?.let { list[it.word] }
            }
            // Completar vale mais que trocar letras quando não há correção certa.
            if (correction == null) complete(base, personal, found)
            near.forEach { found += list[it.word] }
        } else {
            complete(base, personal, found)
        }
        correction?.let {
            // A correção, a palavra completa mais provável e o resto.
            val whole = LinkedHashSet<String>().also { all -> complete(base, personal, all) }.firstOrNull()
            val rest = found.toList()
            found.clear()
            found += it
            if (whole != null) found += whole
            found += rest
        }
        val out = found.filter { it != lower }.map { matchCase(typed, it) }.distinct().filter { it != typed }
        return Result(typed, known, correction?.let { matchCase(typed, it) }, out.take(3))
    }

    private fun complete(base: String, personal: Set<String>, into: MutableSet<String>) {
        if (base.length < 2) return
        var left = 3
        for (word in personal) {
            if (left > 0 && word.length > base.length && fold(word).startsWith(base)) {
                into += word
                left--
            }
        }
        for (i in list.indices) {
            if (left <= 0) return
            if (folded[i].length > base.length && folded[i].startsWith(base) && into.add(list[i])) left--
        }
    }

    private class Near(val word: Int, val cost: Float, val score: Float) {
        /** Perto o bastante para trocar sozinho, sem a pessoa escolher. */
        fun fixes(length: Int) = when {
            length <= 2 -> false
            length == 3 -> cost <= .66f && word < 1500
            length == 4 -> cost <= .85f && word < 12000
            length <= 6 -> cost <= 1.25f
            else -> cost <= 1.9f
        }
    }

    private fun nearest(lower: String, base: String): List<Near> {
        if (base.length < 3) return emptyList()
        val limit = when (base.length) {
            3 -> .9f
            4 -> 1.3f
            5, 6 -> 1.7f
            else -> 2.2f
        }
        val accentTyped = base != lower
        val best = ArrayList<Near>()
        val rows = Rows()
        val bits = letterBits(base)
        // Cada letra que falta de um lado ou do outro custa no mínimo SOUND.
        val spare = (limit / SOUND).toInt()
        for (length in maxOf(1, base.length - 2)..min(base.length + 2, byLength.size - 1)) {
            for (i in byLength[length]) {
                val rarity = ln(i + 8f)
                // A lista está em ordem: daqui em diante só fica pior.
                if (best.size == KEPT && rarity >= best.last().score) break
                if (Integer.bitCount(bits and letters[i].inv()) > spare) continue
                if (Integer.bitCount(letters[i] and bits.inv()) > spare) continue
                var cost = distance(base, folded[i], limit, rows)
                if (cost > limit) continue
                if (accentTyped && folded[i] == list[i]) cost += .1f
                val score = cost * COST_WEIGHT + rarity
                if (best.size == KEPT && score >= best.last().score) continue
                val at = best.indexOfFirst { it.score > score }.let { if (it < 0) best.size else it }
                best.add(at, Near(i, cost, score))
                if (best.size > KEPT) best.removeAt(KEPT)
            }
        }
        return best
    }

    private class Rows {
        var before = FloatArray(MAX_LENGTH + 4)
        var last = FloatArray(MAX_LENGTH + 4)
        var now = FloatArray(MAX_LENGTH + 4)
    }

    /** Distância de edição com pesos; para assim que passa de [limit]. */
    private fun distance(typed: String, word: String, limit: Float, rows: Rows): Float {
        if (abs(typed.length - word.length) * REPEATED > limit) return limit + 1
        for (j in 0..word.length) rows.last[j] = j * MISSING
        for (i in 1..typed.length) {
            val a = typed[i - 1]
            rows.now[0] = i * EXTRA
            var least = rows.now[0]
            for (j in 1..word.length) {
                val b = word[j - 1]
                var cost = rows.last[j - 1] + if (a == b) 0f else swapCost(a, b) + if (i == 1 && j == 1) FIRST else 0f
                val extra = if (i > 1 && typed[i - 2] == a) REPEATED else EXTRA
                cost = min(cost, rows.last[j] + extra)
                val missing = if (j > 1 && word[j - 2] == b) REPEATED else MISSING
                cost = min(cost, rows.now[j - 1] + missing)
                if (i > 1 && j > 1 && a == word[j - 2] && typed[i - 2] == b && a != b) {
                    cost = min(cost, rows.before[j - 2] + TURNED)
                }
                rows.now[j] = cost
                if (cost < least) least = cost
            }
            if (least > limit) return limit + 1
            val reuse = rows.before
            rows.before = rows.last
            rows.last = rows.now
            rows.now = reuse
        }
        return rows.last[word.length]
    }

    private fun swapCost(a: Char, b: Char): Float =
        if (a in 'a'..'z' && b in 'a'..'z') swaps[(a - 'a') * 26 + (b - 'a')] else OTHER

    companion object {
        const val MAX_LENGTH = 28
        private const val KEPT = 4
        private const val COST_WEIGHT = 7f
        private const val MISSING = .75f
        private const val EXTRA = .8f
        private const val REPEATED = .45f
        private const val TURNED = .6f
        private const val NEIGHBOR = .65f
        private const val SOUND = .6f
        private const val OTHER = 1.15f
        private const val FIRST = .3f

        /** Letras que se confundem pelo som. */
        private val SOUNDS = listOf("sc", "sz", "gj", "ie", "ou", "lu", "mn", "xs", "xz", "kc", "kq", "bv", "yi", "vw")

        /** Centro de cada tecla, em larguras de tecla (x, y). */
        private fun keyPositions(language: String): FloatArray {
            val out = FloatArray(52)
            fun row(y: Int, letters: String, start: Float) = letters.forEachIndexed { i, c ->
                out[(c - 'a') * 2] = start + i
                out[(c - 'a') * 2 + 1] = y.toFloat()
            }
            row(0, "qwertyuiop", .5f)
            row(1, "asdfghjkl", if (language == "es") .5f else 1f)
            row(2, "zxcvbnm", 2f)
            return out
        }

        /** Custo de trocar cada letra por cada outra. */
        private fun swapCosts(keys: FloatArray): FloatArray {
            val out = FloatArray(26 * 26) { OTHER }
            for (sound in SOUNDS) {
                out[(sound[0] - 'a') * 26 + (sound[1] - 'a')] = SOUND
                out[(sound[1] - 'a') * 26 + (sound[0] - 'a')] = SOUND
            }
            for (a in 0 until 26) for (b in 0 until 26) {
                val dx = keys[a * 2] - keys[b * 2]
                val dy = keys[a * 2 + 1] - keys[b * 2 + 1]
                val at = a * 26 + b
                if (dx * dx + dy * dy < 1.45f) out[at] = min(out[at], NEIGHBOR)
            }
            return out
        }

        private fun letterBits(word: String): Int {
            var bits = 0
            for (c in word) if (c in 'a'..'z') bits = bits or (1 shl (c - 'a'))
            return bits
        }

        private val MARKS = Regex("\\p{Mn}+")

        fun fold(text: String): String =
            if (text.all { it.code < 128 }) text else Normalizer.normalize(text, Normalizer.Form.NFD).replace(MARKS, "")

        /** "Nao" → "Não", "NAO" → "NÃO"; a palavra que já tem maiúscula a mantém. */
        fun matchCase(typed: String, word: String): String = when {
            typed.length > 1 && typed.all { !it.isLetter() || it.isUpperCase() } -> word.uppercase()
            typed[0].isUpperCase() -> word.replaceFirstChar { it.uppercase() }
            else -> word
        }
    }
}

/** Gírias, abreviações e risadas: escritas de propósito, nunca corrigidas. */
object Slang {
    private val words = (
        // As mais famosas, em qualquer idioma do teclado.
        "pqp wtf rt dd prc pprt fdp mn " +
            // Português.
            "vc vcs cê cês ce ces tb tbm tmb pq pqê oq oqê q qq qnd qdo qto qts qm msm msma mt mto mta mts mtos mtas mtt " +
            "blz flw vlw tlgd tlg sqn slk slc krl crl krai caraio carai poha porra pora bct buct fds pdp pdc ctz cmg ctg " +
            "dps dpois hj hr hrs agr agrr amg amgs amr bjo bjos bjs abs abç abçs att obg obgd obgda pfv pf plmdds " +
            "mds mdds vdd vsf vsfd vtnc vtmnc tnc tmj tmjt tlgd nd ngm gnt glr msg msgs add adm cpf cnpj rg cep " +
            "sdds sdd sla sl ss nn n nss nmrl namoral nois nóis noix eh né ne ta to tá tô tava tavam tamo tamos tão tô " +
            "pro pros pra pras prum numa num duma dum aff affs afs eita oxe oxi uai vish vixe opa epa eai eae iae ae " +
            "mano mana manos parça parças parca brother bro véi vei véio mlk mlks mina minas gado zoeira zueira zuar zoar " +
            "rolê role rolezinho treta tretas crush stalkear shippar trollar printar printei print prints lacrar lacrou " +
            "cringe hype flopar flopou biscoiteiro gratiluz sextou bora partiu deboa suave firmeza belê falou valeu " +
            "fml fmz dms dmais bglh bgl trem trampo trampar busão busao rapeize galera pvt pv dm dms zap zapzap " +
            "sp rj mg ba pr rs sc df " +
            // Inglês e internet.
            "lol lmao lmfao rofl omg omfg idk idc idgaf brb btw imo imho tbh ngl fr frfr ikr smh afk gg wp glhf ez " +
            "nvm np ty tysm thx tks pls plz u ur r y k kk ok oks okay ily ilysm asap fyi irl rn af bff bffs dude " +
            "yolo fomo goat goated sus simp vibe vibes tba tbd eta faq pov ootd tbt nsfw sfw stfu gtfo fu wyd hmu " +
            "gonna wanna gotta gimme lemme kinda sorta dunno ain't cuz cause ya yall y'all bruh sis yo nah yep yeah nope " +
            // Espanhol.
            "xq xfa tqm tkm bn grax ntp nmms alv ptm hdp wey güey we neta porfa finde insta tmb d ke k q"
        ).split(' ').toHashSet()

    /** kkkk, hahaha, rsrs, aaaa, "muitooo": repetição de propósito. */
    private val laugh = Regex("k{2,}|(ha|he|hi|hue|hua|ja|je|rs|ks|sk)*(ha|he|hi|hue|hua|ja|je|rs|ks|sk){2}[hjrk]?|.*(\\p{L})\\3{2,}.*")

    fun accepts(lower: String) = lower in words || laugh.matches(lower)

    /** Trocas certas que a distância entre letras não acha. */
    val fixes = mapOf(
        "pt" to mapOf(
            "concerteza" to "com certeza", "comcerteza" to "com certeza", "derrepente" to "de repente",
            "derepente" to "de repente", "porisso" to "por isso", "oque" to "o que", "porfavor" to "por favor",
            "denovo" to "de novo", "apartir" to "a partir", "atoa" to "à toa", "naum" to "não", "mecher" to "mexer",
            "mecheu" to "mexeu", "mechendo" to "mexendo", "excessão" to "exceção", "excessao" to "exceção",
            "menas" to "menos", "seje" to "seja", "esteje" to "esteja", "enquando" to "enquanto", "axo" to "acho",
            "xegar" to "chegar", "xeguei" to "cheguei", "ancioso" to "ansioso", "anciosa" to "ansiosa",
            "qeu" to "que", "voçe" to "você", "voçê" to "você", "asim" to "assim",
        ),
        "en" to mapOf(
            "i" to "I", "im" to "I'm", "ive" to "I've", "dont" to "don't", "cant" to "can't", "wont" to "won't",
            "isnt" to "isn't", "arent" to "aren't", "wasnt" to "wasn't", "werent" to "weren't", "didnt" to "didn't",
            "doesnt" to "doesn't", "hasnt" to "hasn't", "havent" to "haven't", "hadnt" to "hadn't",
            "couldnt" to "couldn't", "shouldnt" to "shouldn't", "wouldnt" to "wouldn't", "youre" to "you're",
            "theyre" to "they're", "youll" to "you'll", "theyll" to "they'll", "thats" to "that's",
            "whats" to "what's", "theres" to "there's", "teh" to "the", "alot" to "a lot", "i'm" to "I'm",
            "i've" to "I've", "i'll" to "I'll", "i'd" to "I'd",
        ),
        "es" to mapOf("qeu" to "que", "porfavor" to "por favor", "haiga" to "haya", "osea" to "o sea"),
    )
}
