/// Decks prontos. O verso aceita alternativas separadas por "|".
library;

class PresetCard {
  const PresetCard(this.front, this.back);
  final String front;
  final String back;
}

class PresetDeck {
  const PresetDeck({
    required this.key,
    required this.name,
    required this.description,
    required this.cards,
  });

  final String key;
  final String name;
  final String description;
  final List<PresetCard> cards;
}

const _morse = {
  'A': '.-',
  'B': '-...',
  'C': '-.-.',
  'D': '-..',
  'E': '.',
  'F': '..-.',
  'G': '--.',
  'H': '....',
  'I': '..',
  'J': '.---',
  'K': '-.-',
  'L': '.-..',
  'M': '--',
  'N': '-.',
  'O': '---',
  'P': '.--.',
  'Q': '--.-',
  'R': '.-.',
  'S': '...',
  'T': '-',
  'U': '..-',
  'V': '...-',
  'W': '.--',
  'X': '-..-',
  'Y': '-.--',
  'Z': '--..',
  '0': '-----',
  '1': '.----',
  '2': '..---',
  '3': '...--',
  '4': '....-',
  '5': '.....',
  '6': '-....',
  '7': '--...',
  '8': '---..',
  '9': '----.',
};

final morseDeck = PresetDeck(
  key: 'morse',
  name: 'Código Morse',
  description: 'Letras A–Z e números 0–9.',
  cards: [
    for (final entry in _morse.entries)
      PresetCard(
        '${RegExp(r'\d').hasMatch(entry.key) ? 'Número' : 'Letra'} ${entry.key} em Morse',
        entry.value,
      ),
  ],
);

const _brazilCapitals = {
  'do Acre': 'Rio Branco',
  'de Alagoas': 'Maceió',
  'do Amapá': 'Macapá',
  'do Amazonas': 'Manaus',
  'da Bahia': 'Salvador',
  'do Ceará': 'Fortaleza',
  'do Distrito Federal': 'Brasília',
  'do Espírito Santo': 'Vitória',
  'de Goiás': 'Goiânia',
  'do Maranhão': 'São Luís',
  'de Mato Grosso': 'Cuiabá',
  'de Mato Grosso do Sul': 'Campo Grande',
  'de Minas Gerais': 'Belo Horizonte|BH',
  'do Pará': 'Belém',
  'da Paraíba': 'João Pessoa',
  'do Paraná': 'Curitiba',
  'de Pernambuco': 'Recife',
  'do Piauí': 'Teresina',
  'do Rio de Janeiro': 'Rio de Janeiro|Rio',
  'do Rio Grande do Norte': 'Natal',
  'do Rio Grande do Sul': 'Porto Alegre',
  'de Rondônia': 'Porto Velho',
  'de Roraima': 'Boa Vista',
  'de Santa Catarina': 'Florianópolis|Floripa',
  'de São Paulo': 'São Paulo|SP',
  'de Sergipe': 'Aracaju',
  'do Tocantins': 'Palmas',
};

final brazilCapitalsDeck = PresetDeck(
  key: 'capitais-brasil',
  name: 'Capitais do Brasil',
  description: 'Os 26 estados e o Distrito Federal.',
  cards: [
    for (final entry in _brazilCapitals.entries)
      PresetCard('Capital ${entry.key}', entry.value),
  ],
);

const _worldCapitals = {
  'da Alemanha': 'Berlim',
  'da Argentina': 'Buenos Aires',
  'da Austrália': 'Camberra|Canberra',
  'da Áustria': 'Viena',
  'da Bélgica': 'Bruxelas',
  'da Bolívia': 'Sucre|La Paz',
  'do Canadá': 'Ottawa|Otava',
  'do Chile': 'Santiago',
  'da China': 'Pequim|Beijing',
  'da Colômbia': 'Bogotá',
  'da Coreia do Sul': 'Seul',
  'de Cuba': 'Havana',
  'da Dinamarca': 'Copenhague',
  'do Egito': 'Cairo|O Cairo',
  'do Equador': 'Quito',
  'da Espanha': 'Madri|Madrid',
  'dos Estados Unidos': 'Washington|Washington DC|Washington D.C.',
  'da Finlândia': 'Helsinque|Helsinki',
  'da França': 'Paris',
  'da Grécia': 'Atenas',
  'da Holanda (Países Baixos)': 'Amsterdã|Amsterdam',
  'da Hungria': 'Budapeste',
  'da Índia': 'Nova Délhi|Nova Deli|Delhi',
  'da Indonésia': 'Jacarta',
  'da Inglaterra': 'Londres',
  'do Reino Unido': 'Londres',
  'da Irlanda': 'Dublin',
  'de Israel': 'Jerusalém',
  'da Itália': 'Roma',
  'do Japão': 'Tóquio',
  'do Marrocos': 'Rabat',
  'do México': 'Cidade do México',
  'da Nigéria': 'Abuja',
  'da Noruega': 'Oslo',
  'da Nova Zelândia': 'Wellington',
  'do Paraguai': 'Assunção',
  'do Peru': 'Lima',
  'da Polônia': 'Varsóvia',
  'de Portugal': 'Lisboa',
  'da República Tcheca': 'Praga',
  'da Rússia': 'Moscou',
  'da África do Sul': 'Pretória|Cidade do Cabo|Bloemfontein',
  'da Arábia Saudita': 'Riad|Riade',
  'da Suécia': 'Estocolmo',
  'da Suíça': 'Berna',
  'da Tailândia': 'Bangcoc|Bangkok',
  'da Turquia': 'Ancara',
  'da Ucrânia': 'Kiev|Kyiv',
  'do Uruguai': 'Montevidéu',
  'da Venezuela': 'Caracas',
  'do Vietnã': 'Hanói|Hanoi',
  'de Angola': 'Luanda',
  'de Moçambique': 'Maputo',
  'do Quênia': 'Nairóbi',
  'do Irã': 'Teerã',
  'do Iraque': 'Bagdá',
  'do Paquistão': 'Islamabad|Islamabade',
  'das Filipinas': 'Manila',
};

final worldCapitalsDeck = PresetDeck(
  key: 'capitais-mundo',
  name: 'Capitais do mundo',
  description: '${_worldCapitals.length} países dos cinco continentes.',
  cards: [
    for (final entry in _worldCapitals.entries)
      PresetCard('Capital ${entry.key}', entry.value),
  ],
);

/// Nome do elemento → símbolo (primeiros 36 + alguns muito usados).
const _elements = {
  'Hidrogênio': 'H',
  'Hélio': 'He',
  'Lítio': 'Li',
  'Berílio': 'Be',
  'Boro': 'B',
  'Carbono': 'C',
  'Nitrogênio': 'N',
  'Oxigênio': 'O',
  'Flúor': 'F',
  'Neônio': 'Ne',
  'Sódio': 'Na',
  'Magnésio': 'Mg',
  'Alumínio': 'Al',
  'Silício': 'Si',
  'Fósforo': 'P',
  'Enxofre': 'S',
  'Cloro': 'Cl',
  'Argônio': 'Ar',
  'Potássio': 'K',
  'Cálcio': 'Ca',
  'Escândio': 'Sc',
  'Titânio': 'Ti',
  'Vanádio': 'V',
  'Cromo': 'Cr',
  'Manganês': 'Mn',
  'Ferro': 'Fe',
  'Cobalto': 'Co',
  'Níquel': 'Ni',
  'Cobre': 'Cu',
  'Zinco': 'Zn',
  'Gálio': 'Ga',
  'Germânio': 'Ge',
  'Arsênio': 'As',
  'Selênio': 'Se',
  'Bromo': 'Br',
  'Criptônio': 'Kr',
  'Prata': 'Ag',
  'Estanho': 'Sn',
  'Iodo': 'I',
  'Xenônio': 'Xe',
  'Platina': 'Pt',
  'Ouro': 'Au',
  'Mercúrio': 'Hg',
  'Chumbo': 'Pb',
  'Urânio': 'U',
  'Rádio': 'Ra',
  'Radônio': 'Rn',
  'Tungstênio': 'W',
};

const _feminine = {'Prata', 'Platina'};

final periodicTableDeck = PresetDeck(
  key: 'tabela-periodica',
  name: 'Tabela periódica',
  description: 'Símbolo de ${_elements.length} elementos, nos dois sentidos.',
  cards: [
    for (final entry in _elements.entries) ...[
      PresetCard(
        'Símbolo ${_feminine.contains(entry.key) ? 'da' : 'do'} ${entry.key}',
        entry.value,
      ),
      PresetCard('${entry.value} é o símbolo de qual elemento?', entry.key),
    ],
  ],
);

/// Criados sozinhos em toda conta.
final defaultDecks = [brazilCapitalsDeck, worldCapitalsDeck];

/// Tudo o que aparece em "Adicionar deck pronto".
final presetDecks = [...defaultDecks, morseDeck, periodicTableDeck];
