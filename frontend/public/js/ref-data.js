/* ─────────────────────────────────────────────────────────────
   STEP-Up · Jeu de données initial (seeder) des référentiels
   Pays (ISO 3166-1 alpha-2, nom français, capitale), principales villes,
   niveaux d'étude normalisés, années d'études, filières et universités.
   Le même contenu alimente docs/referentiels/seed.sql.
   ───────────────────────────────────────────────────────────── */
(function () {
  // ISO|Nom français|Capitale|Alias de recherche
  const COUNTRIES = `AF|Afghanistan|Kaboul
ZA|Afrique du Sud|Pretoria
AL|Albanie|Tirana
DZ|Algérie|Alger
DE|Allemagne|Berlin
AD|Andorre|Andorre-la-Vieille
AO|Angola|Luanda
AG|Antigua-et-Barbuda|Saint John's
SA|Arabie saoudite|Riyad
AR|Argentine|Buenos Aires
AM|Arménie|Erevan
AU|Australie|Canberra
AT|Autriche|Vienne
AZ|Azerbaïdjan|Bakou
BS|Bahamas|Nassau
BH|Bahreïn|Manama
BD|Bangladesh|Dacca
BB|Barbade|Bridgetown
BE|Belgique|Bruxelles
BZ|Belize|Belmopan
BJ|Bénin|Porto-Novo
BT|Bhoutan|Thimphou
BY|Biélorussie|Minsk|Bélarus
MM|Birmanie|Naypyidaw|Myanmar
BO|Bolivie|Sucre
BA|Bosnie-Herzégovine|Sarajevo
BW|Botswana|Gaborone
BR|Brésil|Brasilia
BN|Brunei|Bandar Seri Begawan
BG|Bulgarie|Sofia
BF|Burkina Faso|Ouagadougou
BI|Burundi|Gitega
KH|Cambodge|Phnom Penh
CM|Cameroun|Yaoundé
CA|Canada|Ottawa
CV|Cap-Vert|Praia|Cabo Verde
CF|Centrafrique|Bangui|République centrafricaine RCA
CL|Chili|Santiago
CN|Chine|Pékin|Beijing
CY|Chypre|Nicosie
CO|Colombie|Bogota
KM|Comores|Moroni
CG|Congo (Brazzaville)|Brazzaville|République du Congo Congo-Brazzaville
CD|République démocratique du Congo|Kinshasa|RDC RD Congo Congo-Kinshasa
KP|Corée du Nord|Pyongyang
KR|Corée du Sud|Séoul
CR|Costa Rica|San José
CI|Côte d'Ivoire|Yamoussoukro
HR|Croatie|Zagreb
CU|Cuba|La Havane
DK|Danemark|Copenhague
DJ|Djibouti|Djibouti
DM|Dominique|Roseau
EG|Égypte|Le Caire
AE|Émirats arabes unis|Abou Dabi|EAU Dubaï
EC|Équateur|Quito
ER|Érythrée|Asmara
ES|Espagne|Madrid
EE|Estonie|Tallinn
SZ|Eswatini|Mbabane|Swaziland
US|États-Unis|Washington|USA Amérique
ET|Éthiopie|Addis-Abeba
FJ|Fidji|Suva
FI|Finlande|Helsinki
FR|France|Paris
GA|Gabon|Libreville
GM|Gambie|Banjul
GE|Géorgie|Tbilissi
GH|Ghana|Accra
GR|Grèce|Athènes
GD|Grenade|Saint-Georges
GT|Guatemala|Guatemala
GN|Guinée|Conakry
GW|Guinée-Bissau|Bissau
GQ|Guinée équatoriale|Malabo
GY|Guyana|Georgetown
HT|Haïti|Port-au-Prince
HN|Honduras|Tegucigalpa
HU|Hongrie|Budapest
IN|Inde|New Delhi
ID|Indonésie|Jakarta
IQ|Irak|Bagdad
IR|Iran|Téhéran
IE|Irlande|Dublin
IS|Islande|Reykjavik
IL|Israël|Jérusalem
IT|Italie|Rome
JM|Jamaïque|Kingston
JP|Japon|Tokyo
JO|Jordanie|Amman
KZ|Kazakhstan|Astana
KE|Kenya|Nairobi
KG|Kirghizistan|Bichkek
KI|Kiribati|Tarawa
KW|Koweït|Koweït
LA|Laos|Vientiane
LS|Lesotho|Maseru
LV|Lettonie|Riga
LB|Liban|Beyrouth
LR|Liberia|Monrovia
LY|Libye|Tripoli
LI|Liechtenstein|Vaduz
LT|Lituanie|Vilnius
LU|Luxembourg|Luxembourg
MK|Macédoine du Nord|Skopje
MG|Madagascar|Antananarivo
MY|Malaisie|Kuala Lumpur
MW|Malawi|Lilongwe
MV|Maldives|Malé
ML|Mali|Bamako
MT|Malte|La Valette
MA|Maroc|Rabat
MH|Îles Marshall|Majuro
MU|Maurice|Port-Louis|Île Maurice
MR|Mauritanie|Nouakchott
MX|Mexique|Mexico
FM|Micronésie|Palikir
MD|Moldavie|Chișinău
MC|Monaco|Monaco
MN|Mongolie|Oulan-Bator
ME|Monténégro|Podgorica
MZ|Mozambique|Maputo
NA|Namibie|Windhoek
NR|Nauru|Yaren
NP|Népal|Katmandou
NI|Nicaragua|Managua
NE|Niger|Niamey
NG|Nigeria|Abuja
NO|Norvège|Oslo
NZ|Nouvelle-Zélande|Wellington
OM|Oman|Mascate
UG|Ouganda|Kampala
UZ|Ouzbékistan|Tachkent
PK|Pakistan|Islamabad
PW|Palaos|Ngerulmud
PS|Palestine|Ramallah
PA|Panama|Panama
PG|Papouasie-Nouvelle-Guinée|Port Moresby
PY|Paraguay|Asuncion
NL|Pays-Bas|Amsterdam|Hollande
PE|Pérou|Lima
PH|Philippines|Manille
PL|Pologne|Varsovie
PT|Portugal|Lisbonne
QA|Qatar|Doha
DO|République dominicaine|Saint-Domingue
CZ|Tchéquie|Prague|République tchèque
RO|Roumanie|Bucarest
GB|Royaume-Uni|Londres|Angleterre Grande-Bretagne UK
RU|Russie|Moscou
RW|Rwanda|Kigali
KN|Saint-Christophe-et-Niévès|Basseterre
LC|Sainte-Lucie|Castries
SM|Saint-Marin|Saint-Marin
VC|Saint-Vincent-et-les-Grenadines|Kingstown
SB|Îles Salomon|Honiara
SV|Salvador|San Salvador
WS|Samoa|Apia
ST|Sao Tomé-et-Principe|São Tomé
SN|Sénégal|Dakar
RS|Serbie|Belgrade
SC|Seychelles|Victoria
SL|Sierra Leone|Freetown
SG|Singapour|Singapour
SK|Slovaquie|Bratislava
SI|Slovénie|Ljubljana
SO|Somalie|Mogadiscio
SD|Soudan|Khartoum
SS|Soudan du Sud|Djouba
LK|Sri Lanka|Sri Jayawardenepura Kotte
SE|Suède|Stockholm
CH|Suisse|Berne
SR|Suriname|Paramaribo
SY|Syrie|Damas
TJ|Tadjikistan|Douchanbé
TZ|Tanzanie|Dodoma
TD|Tchad|N'Djaména
TH|Thaïlande|Bangkok
TL|Timor oriental|Dili|Timor-Leste
TG|Togo|Lomé
TO|Tonga|Nukuʻalofa
TT|Trinité-et-Tobago|Port-d'Espagne
TN|Tunisie|Tunis
TM|Turkménistan|Achgabat
TR|Turquie|Ankara
TV|Tuvalu|Funafuti
UA|Ukraine|Kiev|Kyiv
UY|Uruguay|Montevideo
VU|Vanuatu|Port-Vila
VA|Vatican|Vatican|Saint-Siège
VE|Venezuela|Caracas
VN|Viêt Nam|Hanoï|Vietnam
YE|Yémen|Sanaa
ZM|Zambie|Lusaka
ZW|Zimbabwe|Harare
XK|Kosovo|Pristina
TW|Taïwan|Taipei
HK|Hong Kong|Hong Kong
MO|Macao|Macao
PR|Porto Rico|San Juan
RE|La Réunion|Saint-Denis
GP|Guadeloupe|Basse-Terre
MQ|Martinique|Fort-de-France
GF|Guyane française|Cayenne
YT|Mayotte|Mamoudzou
NC|Nouvelle-Calédonie|Nouméa
PF|Polynésie française|Papeete
GL|Groenland|Nuuk`;

  // Principales villes (la capitale est toujours ajoutée en tête)
  const CITIES = {
    CD: "Kinshasa|Lubumbashi|Mbuji-Mayi|Kisangani|Kananga|Bukavu|Goma|Kolwezi|Likasi|Tshikapa|Matadi|Boma|Muanda|Mbandaka|Kikwit|Uvira|Butembo|Beni|Kalemie|Isiro|Bunia|Gemena|Kindu|Bandundu|Mwene-Ditu|Kabinda|Gbadolite|Lisala|Kamina|Inongo|Boende|Buta|Kenge|Lusambo|Zongo|Mbanza-Ngungu|Kasumbalesa",
    CG: "Pointe-Noire|Dolisie|Nkayi|Owando|Ouesso|Impfondo", AO: "Huambo|Lobito|Benguela|Lubango|Cabinda|Malanje|Soyo",
    RW: "Huye|Rubavu|Musanze|Muhanga", BI: "Bujumbura|Ngozi", UG: "Entebbe|Gulu|Mbarara|Jinja", TZ: "Dar es Salaam|Arusha|Mwanza|Zanzibar|Kigoma",
    ZM: "Ndola|Kitwe|Livingstone|Solwezi", CF: "Berbérati|Bambari", CM: "Douala|Garoua|Bafoussam|Bamenda", GA: "Port-Gentil|Franceville",
    BE: "Anvers|Gand|Liège|Louvain|Louvain-la-Neuve|Namur|Charleroi|Mons|Bruges", FR: "Lyon|Marseille|Toulouse|Lille|Bordeaux|Nantes|Strasbourg|Montpellier|Nice|Rennes|Grenoble",
    CA: "Montréal|Toronto|Québec|Vancouver|Calgary|Gatineau|Sherbrooke", US: "New York|Los Angeles|Chicago|Houston|Atlanta|Boston|San Francisco|Miami|Seattle",
    GB: "Manchester|Birmingham|Édimbourg|Glasgow|Liverpool|Oxford|Cambridge", DE: "Munich|Hambourg|Francfort|Cologne|Stuttgart|Düsseldorf",
    CH: "Genève|Zurich|Lausanne|Bâle|Fribourg|Neuchâtel", LU: "Esch-sur-Alzette", NL: "Rotterdam|La Haye|Utrecht|Eindhoven",
    ES: "Barcelone|Valence|Séville|Bilbao", IT: "Milan|Naples|Turin|Florence|Bologne", PT: "Porto|Coimbra|Braga",
    ZA: "Johannesburg|Le Cap|Durban|Bloemfontein", KE: "Mombasa|Kisumu|Nakuru|Eldoret", NG: "Lagos|Kano|Ibadan|Port Harcourt",
    SN: "Thiès|Saint-Louis|Ziguinchor", CI: "Abidjan|Bouaké|San-Pédro|Korhogo", MA: "Casablanca|Marrakech|Fès|Tanger|Agadir",
    TN: "Sfax|Sousse", DZ: "Oran|Constantine", EG: "Alexandrie|Gizeh", CN: "Shanghai|Canton|Shenzhen|Wuhan", AE: "Dubaï|Charjah",
    IN: "Bombay|Bangalore|Calcutta|Chennai", BR: "São Paulo|Rio de Janeiro|Salvador", ET: "Dire Dawa", GH: "Kumasi|Tamale",
    BJ: "Cotonou|Parakou", TG: "Kara", ML: "Sikasso", BF: "Bobo-Dioulasso", TD: "Moundou", NE: "Zinder", GN: "Kankan",
    MG: "Toamasina|Mahajanga", IL: "Tel Aviv|Haïfa", TR: "Istanbul|Izmir", RU: "Saint-Pétersbourg", JP: "Osaka|Kyoto",
  };

  // Niveaux d'étude normalisés (rank : sert à comparer « niveau minimum requis »)
  const LEVELS = [
    { id: "bac", label: "Diplôme d’État / Baccalauréat", hint: "Fin des humanités", rank: 0, keys: "diplome etat exetat bac humanites secondaire" },
    { id: "pro", label: "BTS / Brevet / Certificat professionnel", hint: "Formation professionnelle", rank: 1, keys: "bts brevet certificat professionnel cap formation technique" },
    { id: "bac2", label: "Bac+2 · DUT, DEUG, G2", hint: "Deux années validées", rank: 2, keys: "dut deug g2 l2 bac 2" },
    { id: "bac3", label: "Graduat / Licence / Bachelor (Bac+3)", hint: "Premier cycle LMD", rank: 3, keys: "graduat licence bachelor l3 g3 bac 3 lmd" },
    { id: "bac4", label: "Bac+4 · Maîtrise, Master 1", hint: "Quatre années validées", rank: 4, keys: "maitrise master 1 m1 bac 4" },
    { id: "bac5", label: "Master / DEA / DESS (Bac+5)", hint: "Dont licence ancien système RDC", rank: 5, keys: "master m2 dea dess bac 5 licence ancien systeme" },
    { id: "ing", label: "Diplôme d’ingénieur (Bac+5)", hint: "Ingénieur civil ou technicien", rank: 5, keys: "ingenieur civil polytechnique bac 5" },
    { id: "doc", label: "Doctorat / PhD (Bac+8)", hint: "Troisième cycle", rank: 8, keys: "doctorat phd these bac 8" },
  ];
  // Année d'études / promotion (formulaire Cohorte 1, section B)
  const PROMOTIONS = [
    { id: "g0", label: "Préparatoire / G0" }, { id: "l1", label: "L1 / G1 (Bac+1)" }, { id: "l2", label: "L2 / G2 (Bac+2)" }, { id: "l3", label: "L3 / G3 (Bac+3)" },
    { id: "m1", label: "Master 1 / L1 ancien système" }, { id: "m2", label: "Master 2 / L2 ancien système" }, { id: "doc", label: "Doctorat" }, { id: "dip", label: "Diplômé(e) (moins de 12 mois)" },
  ];
  const FIELDS = ["Sciences économiques", "Gestion financière", "Comptabilité et audit", "Banque et finance", "Gestion des entreprises", "Marketing", "Ressources humaines",
    "Commerce international", "Logistique et transport", "Droit privé et judiciaire", "Droit public", "Droit économique et social", "Relations internationales",
    "Sciences politiques et administratives", "Sociologie", "Communication et journalisme", "Sciences de l’information et de la communication", "Psychologie",
    "Sciences de l’éducation", "Lettres et langues", "Langues étrangères appliquées", "Histoire", "Informatique", "Informatique de gestion", "Génie logiciel",
    "Réseaux et télécommunications", "Intelligence artificielle et science des données", "Génie civil", "Génie électrique", "Génie mécanique", "Génie des mines",
    "Géologie", "Pétrole et gaz", "Architecture", "Électronique", "Énergies renouvelables", "Médecine", "Santé publique", "Sciences infirmières", "Pharmacie",
    "Biologie médicale", "Agronomie", "Agroéconomie", "Médecine vétérinaire", "Environnement et développement durable", "Chimie", "Physique", "Mathématiques",
    "Statistique", "Géographie et aménagement", "Tourisme et hôtellerie", "Arts et design", "Développement rural", "Gestion de projets"];
  // Universités et instituts supérieurs.
  // RDC : annuaire officiel du Ministère de l'ESURSI (js/ref-universites-cd.js, ~1 000 établissements, 26 provinces).
  // Hors RDC : quelques exemples ; tout établissement absent est ajouté par l'étudiant via « Autre » (validation par l'administrateur).
  const U = (id, name, sigle, country, city, type, commune = "", extra = {}) => ({ id, name, sigle, country, city, type, address: { avenue: "", numero: "", commune }, website: "", status: "validee", created_by: null, ...extra });
  const CD = (window.SUUniversitesCD || []).map(([id, name, sigle, city, province, type, commune, category, agrement, fiche, keys]) =>
    U(id, name, sigle, "CD", city, type, commune, { province, category, agrement, source: "ESURSI", fiche, keys }));
  const UNIVERSITIES = [
    ...CD,
    U("un18", "Université Marien Ngouabi", "UMNG", "CG", "Brazzaville", "public"),
    U("un19", "Université libre de Bruxelles", "ULB", "BE", "Bruxelles", ""),
    U("un20", "Université catholique de Louvain", "UCLouvain", "BE", "Louvain-la-Neuve", ""),
  ];

  const countries = COUNTRIES.split("\n").map((l) => { const [iso, name, capital, alias = ""] = l.split("|"); return { iso, name, capital, alias }; })
    .sort((a, b) => a.name.localeCompare(b.name, "fr"));
  const cityMap = {};
  countries.forEach((c) => { cityMap[c.iso] = [c.capital, ...((CITIES[c.iso] || "").split("|").filter(Boolean))].filter((x, i, a) => a.indexOf(x) === i); });

  window.SUData = { countries, cities: cityMap, levels: LEVELS, promotions: PROMOTIONS, fields: FIELDS, universities: UNIVERSITIES };
})();
