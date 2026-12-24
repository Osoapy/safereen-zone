"""Gera os dicionários do corretor do teclado (android/app/src/main/assets/keyboard).

Fonte: FrequencyWords 2018, de Hermit Dave (conteúdo em CC BY-SA 4.0):
https://github.com/hermitdave/FrequencyWords
Baixe pt_br_50k.txt, en_50k.txt e es_50k.txt numa pasta e rode:

    python tool/keyboard_words.py PASTA

A saída tem uma palavra por linha, da mais usada para a menos usada.
"""

import pathlib
import sys
import unicodedata

OUT = pathlib.Path(__file__).parent.parent / 'android/app/src/main/assets/keyboard'

# Quantas palavras ficam e, por idioma, abaixo de que proporção a forma sem
# acento é só um erro da forma acentuada ("nao" x "não").
LANGUAGES = {
    'pt': ('pt_br', 42000, .08),
    'en': ('en', 32000, 0),
    'es': ('es', 36000, .12),
}

# Formas sem acento que existem de verdade.
KEEP = {
    'pt': 'ira copia duvida influencia ha la fa mare pratica negocio'.split(),
    'en': [],
    'es': 'papa papas limite'.split(),
}

# Erros comuns que aparecem na lista como se fossem palavras.
DROP = {
    'pt': 'video videos recem apos individuo principio tinhamos saimos iriamos '
    'obvio especifica construiram hamburguer papeis juiza caimos senor taxi '
    'ue uo oa ans osu suo sie neel rie bao vinod setes avi ía nã sã iá '
    'voçê voçe concerteza derrepente derepente porisso oque porfavor denovo '
    'apartir atoa naum mecher excessão menas seje esteje enquando '
    'muto esto minh enta faze else poso poque memo cosa asim aida note naos seuss '
    'prece depos apena dios niguem deal della carr primero trees enter part semper'.split(),
    'en': 'dont cant wont im ive youre theyre isnt arent wasnt werent didnt '
    'doesnt hasnt havent hadnt couldnt shouldnt wouldnt thats whats youll '
    'theyll theres alot teh '
    'comme tink fromm wher whee bene eben pleas orry sory hing fiirst fiind '
    'greta bette eveything mooney helo evey happend rong nother'.split(),
    'es': 'ne sae qeu trade lela claes vendio nu andie relamente ev av enter '
    'setas entones entoces tempo much dese tano mamma oslo part'
    'porfavor'.split(),
}

# Palavras de hoje que quase não aparecem em legendas de filme.
EXTRA = (
    'whatsapp zap instagram insta tiktok youtube facebook twitter telegram pix '
    'app apps wifi selfie uber ifood podcast stories story feed post online '
    'link links site email emails notebook netflix spotify google android'
).split()

ONE_LETTER = {'pt': 'aeoéàó', 'en': 'ai', 'es': 'aeoyuó'}


def fold(word):
    return ''.join(
        c for c in unicodedata.normalize('NFD', word) if not unicodedata.combining(c)
    )


def build(source, language):
    name, size, ratio = LANGUAGES[language]
    count = {}
    for line in (source / f'{name}_50k.txt').read_text(encoding='utf-8').splitlines():
        word, n = line.split()
        # Só letras latinas; uma letra só, apenas as que são palavras.
        if not word.isalpha() or not all(
            'LATIN' in unicodedata.name(c, '') for c in word
        ):
            continue
        if len(word) == 1 and word not in ONE_LETTER[language]:
            continue
        count[word] = int(n)

    accented = {}
    for word, n in count.items():
        base = fold(word)
        if base != word:
            accented[base] = max(accented.get(base, 0), n)
    keep, drop = set(KEEP[language]), set(DROP[language])
    words = [
        w
        for w in count
        if w not in drop
        and (w in keep or count[w] >= ratio * accented.get(w, 0))
    ][:size]
    known = set(words)
    words[3000:3000] = [w for w in EXTRA if w not in known]
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / f'{language}.txt').write_text(
        '\n'.join(words) + '\n', encoding='utf-8', newline='\n'
    )
    print(language, len(words))


if __name__ == '__main__':
    for lang in LANGUAGES:
        build(pathlib.Path(sys.argv[1]), lang)
