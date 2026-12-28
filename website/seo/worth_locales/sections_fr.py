"""French long-form sections and extra FAQs for twelve /fr/worth guides.

Read by build_worth_i18n.deep("fr"). `SECTIONS[slug]` and `FAQS[slug]` have
guide_sections' shapes: each section an h2 with paragraphs, an optional list
and an optional two-column table whose first row is its header; each FAQ a
(question, answer) pair shown after the item's own `faqs` in fr.py.

Translated from the English guides (guide_sections.SECTIONS and FAQS, and the
inline `sections` of Coach, Dr. Martens, KitchenAid and Le Creuset in
build_seo.ITEMS). Informal (tu), as in fr.py. Every fact is the English
guide's; dollar figures are kept as they are, never converted. "Where to sell"
is written for a reader in France: Vinted and Leboncoin first, US-only
marketplaces dropped, and so are sentences that only hold in the US (eBay US
fees, the US Le Creuset warranty, Lululemon's US Like New program, Coach
(Re)Loved). The four inline guides get no extra FAQs: fr.py already carries
their two.
"""

SNAP = "Ou prends-le en photo avec SnapWorth pour obtenir une fourchette estimée, avec un niveau de confiance."
SNAP_PAIR = "Ou prends ta paire en photo avec SnapWorth pour obtenir une fourchette estimée, avec un niveau de confiance."

SECTIONS = {
    "levis-501-vintage": [
        {"h2": "Comment dater ton Levi's 501",
         "paras": ["Quelques détails sur l'onglet, les coutures, le bouton et les étiquettes rattachent un 501 à une époque, "
                   "et c'est l'époque que paient les acheteurs de vintage. Lis-les ensemble : pris un par un, chacun peut "
                   "t'induire en erreur.",
                   "Levi's fabrique aussi des rééditions d'anciens 501 dans sa ligne Levi's Vintage Clothing. Elles copient "
                   "fidèlement les anciens détails et se vendent bien, mais ce n'est pas du vrai vintage : vérifie les "
                   "étiquettes avant de parler de vintage."],
         "bullets": ["Onglet rouge : un onglet marqué LEVI'S en capitales, le fameux Big E, signale un jean fabriqué avant "
                     "1971. Après, l'onglet indique Levi's, avec un petit e.",
                     "Selvedge : retourne le jean et regarde la couture extérieure de la jambe. Un bord fini et net avec "
                     "un liseré rouge, c'est du selvedge redline, utilisé sur les 501 jusqu'au début des années 1980.",
                     "Patch arrière : les patchs en cuir ont laissé place au papier ou au carton dans les années 1950 ; "
                     "un patch en cuir sur un jean d'origine indique donc un modèle ancien.",
                     "Bouton du haut : un numéro est frappé au dos du bouton du haut. Il identifie l'usine, et les "
                     "collectionneurs s'en servent pour savoir où le jean a été fabriqué.",
                     "Étiquettes d'entretien : les jeans à partir des années 1970 ont des étiquettes d'entretien cousues à "
                     "l'intérieur. La plupart de ceux marqués Made in USA datent d'avant 2003, quand Levi's a fermé ses "
                     "dernières usines américaines ; quelques lignes premium plus récentes ont aussi été fabriquées aux "
                     "États-Unis, donc regarde aussi les autres indices.",
                     "Couleur de l'onglet : les 501 portent l'onglet rouge. Un onglet orange correspond à une autre "
                     "ligne Levi's."],
         "table": []},
        {"h2": "Ce qui fait baisser le prix",
         "paras": ["Le denim vintage pardonne beaucoup. Le délavage, l'usure honnête et les anciennes réparations font partie "
                   "de ce que cherchent les acheteurs ; les dégâts qui empêchent de porter le jean, non."],
         "bullets": ["Entrejambe craqué et trous aux fesses : le défaut grave le plus courant sur les 501 très portés.",
                     "Jean retouché : une taille reprise ou un ourlet coupé change les mesures sur lesquelles les acheteurs "
                     "filtrent. Signale-le dans l'annonce.",
                     "Taches, peinture et traces de javel, sauf si elles font partie d'un look recherché.",
                     "Étiquettes absentes ou effacées : le jean est plus difficile à dater, donc à vendre au prix du vintage.",
                     "Passants de ceinture et boutonnières détendus ou cassés.",
                     "Mauvaises mesures : après des années de lavage, un 501 vintage mesure souvent moins que la taille de "
                     "l'étiquette. Indique le tour de taille et l'entrejambe mesurés à plat."],
         "table": []},
        {"h2": "Comment estimer ce que vaut ton 501",
         "paras": ["Commence par l'époque, puis l'état, puis la taille. Un jean fabriqué aux États-Unis, dans une taille "
                   "courante et en bon état, se situe dans la ligne vintage du tableau ci-dessus ; un Big E ou un selvedge "
                   "peut aller bien au-delà."],
         "bullets": ["Date le jean grâce à l'onglet, au selvedge, au patch et aux étiquettes décrits plus haut.",
                     "Mesure la taille à plat, d'un bord à l'autre en haut, et double le chiffre ; puis l'entrejambe, de la "
                     "couture de l'entrejambe jusqu'à l'ourlet.",
                     "Compare avec les annonces vendues sur eBay, filtrées sur les objets vendus, pour la même époque et les "
                     "mêmes mesures.",
                     "Photographie de près l'onglet, le patch arrière, le dos du bouton, l'étiquette d'entretien et le "
                     "selvedge s'il y en a un.",
                     SNAP],
         "table": []},
    ],

    "north-face-nuptse-700": [
        {"h2": "Comment identifier ta Nuptse",
         "paras": ["The North Face a sorti la première Nuptse en 1992. La veste qu'on voit aujourd'hui sur la plupart des sites "
                   "de revente est la 1996 Retro Nuptse, une réédition de la version du milieu des années 90, garnie de duvet "
                   "d'oie 700 cuin et faite en nylon ripstop brillant.",
                   "Le 700 du nom, c'est le pouvoir gonflant du duvet, qui mesure à quel point il gonfle. La capuche se range "
                   "dans le col : une Nuptse qui semble ne pas avoir de capuche l'a peut-être simplement rangée."],
         "bullets": ["Étiquette d'entretien : à l'intérieur de la veste. Elle donne la référence du modèle, qui commence par "
                     "NF0A, le garnissage et le tissu. Cherche cette référence pour trouver le modèle et le coloris exacts.",
                     "Étiquette du duvet : The North Face certifie son duvet selon le Responsible Down Standard, et "
                     "l'étiquette l'indique.",
                     "Logos : un logo brodé sur la poitrine gauche et un autre au dos, sur l'épaule droite. Sur une vraie "
                     "veste, les lettres sont nettes, régulièrement espacées et ne se touchent pas.",
                     "Versions femme, enfant et sans manches : chacune a sa propre référence. Précise laquelle tu as.",
                     "Vestes vintage des années 1990 : les anciennes étiquettes et les anciens coloris attirent les "
                     "collectionneurs. Photographie l'étiquette si la veste est ancienne."],
         "table": []},
        {"h2": "Ce qui fait baisser le prix",
         "paras": ["Une Nuptse vaut ce que vaut son duvet. Vérifie le gonflant et le tissu extérieur avant de juger son état."],
         "bullets": ["Duvet aplati ou en paquets : secoue la veste et repère les compartiments vides. Un lavage puis un "
                     "séchage en machine à basse température avec des balles de séchage suffisent souvent à lui rendre "
                     "son gonflant.",
                     "Plumes qui traversent le tissu ou s'échappent par les coutures.",
                     "Déchirures, brûlures et patchs de réparation sur le nylon.",
                     "Saleté et aspect lustré aux poignets, au col et au bas, là où le tissu absorbe le sébum.",
                     "Fermetures éclair qui accrochent ou cassées, tirettes manquantes.",
                     "Décoloration, surtout sur les vestes noires."],
         "table": []},
        {"h2": "Comment estimer ce que vaut ta Nuptse",
         "paras": ["Les contrefaçons sont courantes : le prix d'une Nuptse d'occasion dépend autant de la façon dont ton "
                   "annonce prouve qu'elle est authentique que de son état."],
         "bullets": ["Trouve la référence sur l'étiquette d'entretien et cherche-la avec le mot sold.",
                     "Compare avec les annonces vendues sur eBay, Grailed et Depop pour le même modèle, le même coloris et "
                     "la même taille.",
                     "Photographie les deux logos, l'étiquette d'entretien, l'étiquette du duvet, les tirettes et toute "
                     "trace d'usure.",
                     "Mets-la en vente dès octobre, quand les recherches des acheteurs commencent à grimper avant l'hiver.",
                     "Ou prends-la en photo avec SnapWorth pour obtenir une fourchette estimée, avec un niveau de confiance."],
         "table": []},
    ],

    "coach-leather-handbag": [
        {"h2": "Les modèles Coach et leur prix de revente",
         "paras": ["La plupart des sacs Coach d'occasion se vendent entre 40 et 150 $, mais le modèle compte plus que le logo. "
                   "Les anciens sacs tout cuir et quelques lignes actuelles en cuir se vendent bien au-dessus, tandis que "
                   "les pièces en toile Signature et les modèles outlet se vendent généralement en dessous. Ce sont des "
                   "prix typiques aux États-Unis pour des sacs complets en bon état ; les très beaux exemplaires et les "
                   "coloris recherchés sont en haut de la fourchette.",
                   "Les modèles actuels comme le Tabby et le Rogue font exception : ce sont des sacs en cuir récents, "
                   "vendus plein tarif, qui se revendent donc plus cher que la plupart des Coach vintage."],
         "bullets": [],
         "table": [["Modèle", "Prix d'occasion typique"],
                   ["Rogue (actuel, cuir)", "$300–$650"],
                   ["Tabby 20 / Tabby 26 (actuel)", "$90–$220"],
                   ["Époque Bonnie Cashin (1962–1974)", "$175–$600+"],
                   ["Willis vintage", "$80–$200"],
                   ["Court bag vintage", "$50–$150 (restauré, jusqu'à environ $200)"],
                   ["Toile Signature C (années 2000)", "$20–$60"],
                   ["Modèles fabriqués pour l'outlet", "$15–$50"]]},
        {"h2": "Comment estimer ce que vaut ton sac Coach",
         "paras": ["Tu peux obtenir un chiffre réaliste en quelques minutes : identifie le sac, puis compare-le à des sacs "
                   "semblables qui se sont réellement vendus."],
         "bullets": ["Trouve le modèle : lis l'écusson (le « creed ») à l'intérieur du sac. Sur la plupart des sacs fabriqués "
                     "à partir de 1994, les quatre chiffres ou plus après le tiret sont la référence du modèle : cherche "
                     "« Coach » suivi de ce numéro pour trouver son nom.",
                     "Vérifie la matière : le tout cuir vaut nettement plus que la toile Signature enduite avec finitions "
                     "en cuir.",
                     "Juge l'état honnêtement : regarde les coins, les bords des anses, les attaches de la bandoulière, la "
                     "doublure, les ferrures et l'odeur. Un cuir sec ou craquelé place le sac en bas de sa fourchette.",
                     "Note ce qui est fourni : la bandoulière amovible d'origine, l'étiquette et le pochon aident tous.",
                     "Compare les prix de vente, pas les prix demandés : sur eBay, filtre sur les objets vendus. Prends le "
                     "milieu de ce que tu trouves, pas la vente la plus haute.",
                     "Ou prends ton sac en photo avec SnapWorth pour obtenir une fourchette estimée, avec un niveau de "
                     "confiance."],
         "table": []},
        {"h2": "Comment dater un sac Coach",
         "paras": ["L'écusson, ce carré de cuir estampé à l'intérieur de la plupart des sacs Coach, est le moyen le plus rapide "
                   "de le dater. Coach n'a jamais publié de clé de lecture : les guides de collectionneurs s'accordent sur "
                   "les formats, mais peuvent différer d'un an çà et là.",
                   "Un numéro d'écusson ne prouve pas à lui seul qu'un sac est authentique : les contrefaçons copient "
                   "souvent de vrais numéros, alors vérifie aussi les coutures, le cuir et les ferrures."],
         "bullets": ["Made in New York City ou Made in the United States sur l'écusson : une production plus ancienne, qui "
                     "se vend généralement plus cher.",
                     "Les sacs des années 1960 n'ont souvent aucun numéro de série ; Bonnie Cashin a dessiné pour Coach de "
                     "1962 à 1974.",
                     "Années 1970–1980 : des numéros composés uniquement de chiffres, propres à chaque sac.",
                     "À partir de 1994 : une lettre, un ou deux chiffres, une lettre, un tiret et quatre chiffres. La "
                     "première lettre est le mois (A = janvier, sans le I), le chiffre est l'année, la seconde lettre est "
                     "l'usine et les quatre derniers chiffres sont le modèle : K8P-9870 est donc un Court bag (modèle "
                     "9870) d'octobre 1998.",
                     "Fin des années 1990 et années 2000 : les écussons nomment d'autres pays, Costa Rica, Porto Rico, "
                     "Italie puis l'Asie, à mesure que la production partait à l'étranger.",
                     "2014–2016 : beaucoup d'écussons sont restés vierges, avec la référence sur une petite étiquette en "
                     "tissu blanc dans une couture ou une poche.",
                     "Un F au début de la référence signifie généralement que le sac a été fabriqué pour Coach Outlet, qui "
                     "se vend moins cher que les lignes plein tarif."],
         "table": []},
        {"h2": "Où vendre un sac Coach",
         "paras": ["Le bon endroit dépend du sac. Le cuir vintage trouve ses collectionneurs sur eBay ; les sacs de plus grande "
                   "valeur comme le Rogue peuvent valoir un dépôt-vente."],
         "bullets": ["Vinted : aucun frais de vente pour le vendeur, la protection acheteurs étant payée par l'acheteur.",
                     "Leboncoin : vente en main propre près de chez toi, sans envoi, idéale pour les sacs de moindre valeur.",
                     "eBay : la plus large audience et le meilleur endroit pour étudier les prix de vente ; un bon choix "
                     "pour les Coach vintage et les coloris rares.",
                     "Vestiaire Collective et autres sites de dépôt-vente : à envisager pour les sacs plus chers, en "
                     "échange d'une commission plus élevée."],
         "table": []},
    ],

    "air-jordan-1": [
        {"h2": "High, Mid ou Low : quelle Air Jordan 1 as-tu ?",
         "paras": ["L'Air Jordan 1 est sortie en 1985, dessinée par Peter Moore pour la première chaussure signature de "
                   "Michael Jordan. Les coloris Chicago, Bred et Royal datent de cette première série, et leurs rééditions "
                   "font partie des paires les plus recherchées.",
                   "Après le coloris, c'est la version qui fait le plus varier le prix. Les Retro High OG, à la forme "
                   "montante d'origine, se vendent le plus cher ; les Mid se vendent bien moins cher."],
         "bullets": ["Retro High OG : une étiquette Nike Air sur la languette et le logo Wings sur le col. Beaucoup ont un "
                     "code style qui commence par 555088.",
                     "Mid : un col plus bas et un logo Jumpman sur la languette. Beaucoup ont un code style qui commence "
                     "par 554724.",
                     "Low : une chaussure basse, vendue en grand nombre dans des coloris de sortie classique.",
                     "Étiquette de pointure : à l'intérieur de la languette, avec le code style, la pointure, le pays de "
                     "fabrication et une période de production. Le code style doit correspondre à l'étiquette de la boîte.",
                     "Donne le nom du coloris tel que les acheteurs le connaissent, comme Chicago, Bred ou Royal, et "
                     "l'année de sortie si tu la connais."],
         "table": []},
        {"h2": "Ce qui fait baisser le prix",
         "paras": ["Les Jordan 1 sont des chaussures en cuir à semelle cupsole, et l'usure apparaît toujours aux mêmes "
                   "endroits. Juge-les à la lumière du jour et photographie chacun de ces points."],
         "bullets": ["Plis sur l'avant : presque toutes les paires portées en ont, et des plis profonds font glisser la "
                     "paire vers la ligne « Portées ».",
                     "Talons frottés et semelles extérieures usées.",
                     "Semelles intermédiaires jaunies et peinture craquelée sur la semelle intermédiaire.",
                     "Éraflures, taches et cuir craquelé, surtout sur les paires anciennes.",
                     "Boîte absente ou abîmée, ou boîte dont l'étiquette ne correspond pas aux chaussures.",
                     "Lacets ou semelles intérieures remplacés : garde les originaux avec la paire si tu les as."],
         "table": []},
        {"h2": "Comment estimer ce que valent tes Jordan 1",
         "paras": ["Deux paires qui se ressemblent peuvent valoir des centaines de dollars d'écart : fixe le prix d'après la "
                   "sortie exacte, pas d'après le nom du modèle."],
         "bullets": ["Trouve le code style sur l'étiquette de pointure et cherche-le. Il t'indique la sortie exacte, et c'est "
                     "elle qui fait le prix.",
                     "Regarde les ventes récentes de ce code sur StockX ou GOAT pour les paires deadstock.",
                     "Pour une paire portée, compare avec les annonces vendues sur eBay pour des paires portées de la même "
                     "sortie ; les moyennes des plateformes décrivent des paires neuves.",
                     "Photographie les deux côtés, le talon, les semelles, l'étiquette de pointure, le logo Wings et "
                     "l'étiquette de la boîte.",
                     SNAP_PAIR],
         "table": []},
    ],

    "adidas-samba": [
        {"h2": "Comment savoir quelle Samba tu as",
         "paras": ["La Samba date d'environ 1950 : Adidas l'a créée comme chaussure d'entraînement de football pour les "
                   "terrains durs et gelés. Elle est devenue une chaussure de tribune et de rue, et la Samba OG, avec son "
                   "renfort en T en daim sur l'avant et sa semelle en gomme, est la version que la plupart des gens veulent "
                   "aujourd'hui.",
                   "Plusieurs chaussures portent le nom Samba, et elles ne se vendent pas au même prix. Vérifie le code "
                   "style sur l'étiquette de la languette avant de publier ton annonce."],
         "bullets": ["Samba OG : tige en cuir, renfort en T en daim, semelle en gomme et Samba écrit en lettres dorées sur le "
                     "côté. La blanche classique est la B75806 et la noire classique la B75807.",
                     "Samba ADV : la version d'Adidas Skateboarding, conçue pour le skate.",
                     "Samba XLG, Decon et autres versions : des déclinaisons plus récentes avec leurs propres codes style. "
                     "Indique la version dans ton titre, car c'est ce que cherchent les acheteurs.",
                     "Collaborations : les paires faites avec des créateurs comme Wales Bonner portent leur propre marquage "
                     "et se vendent au-dessus des fourchettes indiquées ici.",
                     "Étiquette de la languette : elle indique le code style, la pointure et le pays de fabrication. Elle "
                     "doit correspondre à l'étiquette de la boîte."],
         "table": []},
        {"h2": "Ce qui fait baisser le prix",
         "paras": ["Ce qui donne son allure à une Samba est justement ce qui s'use : le daim de l'avant, la semelle en gomme "
                   "et les bandes."],
         "bullets": ["Semelle en gomme qui fonce ou jaunit : la gomme naturelle s'oxyde avec le temps et la lumière, donc même "
                     "des paires jamais portées changent de couleur.",
                     "Daim du renfort en T éraflé ou aplati.",
                     "Plis sur le cuir de l'avant et usure du talon.",
                     "Bandes qui se décollent et coutures qui lâchent.",
                     "Crampons du talon usés, ce qui se voit vite sur cette semelle fine.",
                     "Pas de boîte, ou une boîte dont l'étiquette ne correspond pas à celle de la languette."],
         "table": []},
        {"h2": "Comment estimer ce que valent tes Samba",
         "paras": ["Les OG classiques noires et blanches sont fabriquées en grand nombre : leur prix suit donc de près leur "
                   "état. Les coloris limités et les collaborations suivent plutôt la demande."],
         "bullets": ["Trouve le code style sur l'étiquette de la languette et cherche-le.",
                     "Regarde les ventes récentes sur StockX pour les paires deadstock de ce code.",
                     "Pour une paire portée, compare avec les annonces vendues sur Depop et eBay pour des paires portées.",
                     "Brosse le daim et essuie le cuir et la semelle avant les photos, et montre de près l'avant, la "
                     "semelle et l'étiquette de la languette.",
                     SNAP_PAIR],
         "table": []},
    ],

    "le-creuset-dutch-oven": [
        {"h2": "Prix des cocottes Le Creuset selon la taille",
         "paras": ["Les données les plus solides que nous avons trouvées concernent la cocotte ronde de 5,5 quarts, la 26. "
                   "Dans les ventes eBay de fin septembre à début décembre 2026, le prix médian était d'environ 140 $ pour "
                   "les cocottes d'occasion et d'environ 276 $ pour les neuves. Ce chiffre d'occasion ne repose que sur "
                   "15 ventes.",
                   "Les autres lignes sont des estimations tirées d'un guide de prix qui ne dit pas s'il compte des ventes "
                   "ou des prix demandés. Elles décrivent des cocottes en excellent état : attends-toi à moins pour une "
                   "cocotte tachée ou écaillée. Ce guide est un peu plus haut que notre tableau par état."],
         "bullets": [],
         "table": [["Taille ou type", "Prix typique"],
                   ["Ronde 5,5 qt (26), occasion", "Environ $140, d'après les ventes"],
                   ["Ronde 5,5 qt (26), neuve", "Environ $276, d'après les ventes"],
                   ["Ronde ou ovale 3,5 qt, excellent état", "$110–$190 (estimation)"],
                   ["Ronde 5,5 qt, coloris actuel, excellent état", "$180–$280 (estimation)"],
                   ["Ronde 7,25 qt (28), excellent état", "$200–$320 (estimation)"],
                   ["Fabriquée en France, avant 1990", "$120–$400 (estimation)"]]},
        {"h2": "Ce que signifie le numéro sous la cocotte",
         "paras": ["Le nombre à deux chiffres moulé dans la cocotte et le couvercle est la taille en centimètres : le diamètre "
                   "d'une cocotte ronde ou la longueur d'une ovale, sans les poignées.",
                   "Certaines cocottes anciennes portent aussi une lettre. Les tailles correspondant aux lettres ont changé "
                   "au fil du temps : un couvercle avec la même lettre, mais d'une autre époque, peut ne pas aller."],
         "bullets": [],
         "table": [["Numéro sur une cocotte ronde", "Contenance"],
                   ["20", "2,75 qt"],
                   ["22", "3,5 qt"],
                   ["24", "4,5 qt"],
                   ["26", "5,5 qt"],
                   ["28", "7,25 qt"],
                   ["30", "9 qt"],
                   ["34", "13,25 qt"]]},
        {"h2": "Comment dater une cocotte Le Creuset",
         "paras": ["Nous n'avons trouvé aucun code de date publié pour ces cocottes : l'âge se déduit de plusieurs indices lus "
                   "ensemble. Ce sont surtout des collectionneurs qui les ont établis, c'est donc un repère et non une "
                   "preuve."],
         "bullets": ["Dessous : un fond nervuré est typique des années 1950 et 1960. Une fonte nue et plate suggère la fin des "
                     "années 1960 à la fin des années 1990. Un fond plat émaillé indique environ 2000 ou après.",
                     "Losange : un numéro de taille dans un losange désignerait une cocotte ancienne, d'environ 1957 ou "
                     "avant.",
                     "Couvercle : les poignées en anse sont antérieures aux boutons ronds.",
                     "Bouton et poignées : la ligne Signature est arrivée en 2010 avec des poignées plus grandes et un "
                     "bouton noir résistant jusqu'à 480 °F. Les boutons noirs plus anciens allaient jusqu'à 375 °F.",
                     "Design : la Coquelle anguleuse de Raymond Loewy est sortie à la fin des années 1950 et a été rééditée "
                     "en 2014, avec alors un fond plat émaillé. La cocotte Mama d'Enzo Mari date des années 1970, et la "
                     "Futura de 1987.",
                     "Marquages : cherche Le Creuset et France, ou Made in France, sous la cocotte."],
         "table": []},
        {"h2": "Les coloris et les designs qui valent plus",
         "paras": ["Ce sont les coloris arrêtés qu'il faut vérifier. Parmi eux figurent Fennel, Fig, Indigo, Persimmon, Kiwi, "
                   "Dijon et Soleil. Le Volcanique (Flame), l'orange-rouge, est ancien mais toujours fabriqué : à lui seul, "
                   "il ne rend pas une cocotte rare.",
                   "Les designs inhabituels peuvent dépasser largement la fourchette normale. Une série de ventes eBay "
                   "comprenait une cocotte Enzo Mari en boîte à 530 $, une cocotte Petits Fruits à 400 $ et une cocotte "
                   "ballon de la Coupe du monde 1998 à 350 $. Ce sont des ventes isolées de pièces de collection, qui en "
                   "disent peu sur une simple ronde de 5,5 quarts."],
         "bullets": [],
         "table": []},
        {"h2": "Éclats, taches et autres défauts",
         "paras": ["Regarde d'abord l'intérieur. Un éclat sur la surface de cuisson est le défaut qui compte le plus, car "
                   "l'émail peut continuer à s'écailler dans les aliments. Un éclat à l'extérieur est surtout esthétique si "
                   "la fonte n'est pas fendue."],
         "bullets": ["Éclats à l'extérieur : un guide de prix place une telle cocotte entre 40 et 110 $. Un autre conseille de "
                     "retirer 30 à 50 %.",
                     "Fines fissures dans l'émail intérieur : environ 40 à 60 % du prix d'une cocotte intacte, selon une "
                     "estimation.",
                     "Couvercle manquant : un guide retire 25 à 40 $.",
                     "Bouton usé ou manquant : un bouton neuf en acier chez Le Creuset coûte environ 24 à 30 $, c'est donc "
                     "une réparation peu chère."],
         "table": []},
        {"h2": "Où vendre une cocotte Le Creuset",
         "paras": ["Ces cocottes sont lourdes, et ça oriente le choix. Une ronde de 5,5 quarts est annoncée à environ 16 lb, "
                   "ou 18 lb emballée. Pèse la tienne dans son carton avant de proposer un prix d'envoi."],
         "bullets": ["Leboncoin : vente en main propre, sans envoi et sans risque d'éclat pendant le transport ; idéal pour "
                     "les coloris courants et les grandes tailles.",
                     "Vinted : aucun frais de vente pour le vendeur ; vérifie avant de publier que le format de colis "
                     "choisi accepte un paquet aussi lourd.",
                     "eBay : la plus large audience, et le meilleur choix pour les coloris arrêtés et les designs de "
                     "collection.",
                     "Emballage : emballe le couvercle et la cocotte séparément pour qu'ils ne puissent pas s'entrechoquer.",
                     "Photos : montre le dessous avec son numéro, l'intérieur à la lumière du jour, le bord et chaque éclat "
                     "de près."],
         "table": []},
    ],

    "dr-martens-1460-boots": [
        {"h2": "Prix des Dr. Martens 1460 selon leur lieu de fabrication",
         "paras": ["Le pays sur l'étiquette fait plus varier le prix que tout le reste. Dans les ventes eBay aux États-Unis de "
                   "paires d'occasion, de septembre à début décembre 2026, le prix médian d'une 1460 marquée Made in England "
                   "était d'environ 99 $. Pour une paire fabriquée ailleurs, ou sans origine indiquée, il était d'environ "
                   "50 $.",
                   "Les fourchettes ci-dessous sont la moitié centrale de ces ventes : un quart des paires s'est vendu moins "
                   "cher, un quart plus cher. Le vintage ne gagne pas toujours : beaucoup de paires présentées comme "
                   "vintage Made in England sont très usées, ou sont des chaussures basses ou des bottes coquées, et leur "
                   "prix médian était d'environ 75 $. C'est plus large que le tableau par état ci-dessus, qui décrit une "
                   "paire typique dans chaque état."],
         "bullets": [],
         "table": [["Type", "Prix d'occasion typique (vendu)"],
                   ["1460, Made in England", "$70–$150"],
                   ["Tout modèle présenté comme vintage Made in England", "$50–$115"],
                   ["1460, fabriquée ailleurs ou origine non précisée", "$34–$75"],
                   ["Jadon à plateforme", "$44–$93"],
                   ["Chelsea boot 2976", "$33–$70"],
                   ["Chaussure 1461, fabriquée ailleurs ou origine non précisée", "$42–$75"]]},
        {"h2": "Comment savoir si tes Docs sont Made in England",
         "paras": ["Regarde d'abord la languette du talon, puis l'étiquette. Jusqu'en 2003, la marque fabriquait ses bottines "
                   "dans le Northamptonshire. La majeure partie de la production est ensuite partie à l'étranger, et une "
                   "ligne premium plus restreinte a continué à l'usine de Wollaston.",
                   "Un marquage Made in England ne veut donc pas dire ancien. La même usine vend encore une 1460 Vintage "
                   "neuve à 280 $, et ce modèle est une bottine actuelle au style ancien."],
         "bullets": ["Languette du talon : les paires de la ligne premium portent la mention Made in England sur la languette. "
                     "La 1460 Vintage actuelle a une languette signée en lettres dorées.",
                     "Étiquette d'origine : les paires standard sont aujourd'hui surtout fabriquées en Chine, au Vietnam, au "
                     "Laos et en Thaïlande.",
                     "Cuir : l'actuelle 1460 Vintage fabriquée en Angleterre utilise du Quilon, dont la base fauve "
                     "apparaît là où la surface s'use. Un testeur a constaté que des paires thaïlandaises éraflées "
                     "restaient noires.",
                     "Âge : les étiquettes et les marquages de semelle ont changé au fil des ans, mais nous n'avons trouvé "
                     "aucune clé publiée qui permette de dater une paire à l'année près. Une étiquette anglaise sans autre "
                     "indice dit seulement que les bottines peuvent dater d'avant 2003."],
         "table": []},
        {"h2": "Quel cuir tu as et comment il vieillit",
         "paras": ["Indique le cuir dans ton annonce, car les acheteurs le recherchent. Nous n'avons pas trouvé de prix de "
                   "vente fiables par type de cuir : il n'y a donc pas de chiffres en dollars ici."],
         "bullets": [],
         "table": [["Cuir", "Comment le reconnaître"],
                   ["Smooth", "Finition lisse et poncée ; rigide tant qu'il n'est pas fait"],
                   ["Nappa", "Souple, épais et lisse ; garde sa forme"],
                   ["Virginia", "Souple, à grain fin et légèrement grainé"],
                   ["Crazy Horse", "Ciré et vieilli ; la couleur change quand on le frotte"],
                   ["Quilon", "Noir ou bordeaux sur une base fauve ; texturé et rigide"],
                   ["Patent Lamper", "Cuir verni brillant"],
                   ["Felix Rub Off", "Synthétique mat, pas du cuir"]]},
        {"h2": "Ce qu'il faut vérifier avant de fixer le prix",
         "paras": ["De bonnes semelles comptent plus que les éraflures, car c'est la semelle qui est difficile à réparer. "
                   "Elle est thermosoudée à une trépointe en plastique : le cordonnier doit la découper, et tous ne "
                   "prennent pas le travail. La facture peut approcher le prix d'une paire neuve.",
                   "Une paire à la semelle usée jusqu'au bout se vend donc généralement en l'état, en bas de fourchette, "
                   "avec l'usure bien montrée."],
         "bullets": ["Crampons : photographie les deux semelles et les talons. Des crampons usés font baisser l'état.",
                     "Tige : cherche les plis profonds et les éraflures. Un cuir qui craquelle et pèle peut aussi trahir "
                     "une contrefaçon en cuir reconstitué.",
                     "Coutures : elles doivent être régulières et traverser le bord de la semelle. Le jaune est la couleur "
                     "signature, mais les vraies paires existent aussi avec un fil noir ou blanc.",
                     "Orthographe : une étiquette ou une semelle où le nom est mal écrit est un signal d'alerte.",
                     "Plateformes : une semelle de Jadon abîmée coûte cher à réparer, voire ne se répare pas."],
         "table": []},
        {"h2": "Où vendre des Dr. Martens",
         "paras": ["Pour la plupart des paires, le choix se fait entre l'audience et les frais."],
         "bullets": ["Vinted : aucun frais de vente pour le vendeur, la protection acheteurs étant payée par l'acheteur.",
                     "Leboncoin : vente en main propre près de chez toi, sans envoi.",
                     "eBay : l'endroit le plus simple pour vérifier les prix de vente, et un bon choix pour les paires Made "
                     "in England qu'un collectionneur pourrait rechercher.",
                     "Depop : à essayer pour les modèles actuels et les plateformes.",
                     "Vestiaire Collective : nous y avons vu une 1460 homme en très bon état marquée vendue à environ 84 $. "
                     "C'est une seule vente : ne la prends pas pour le prix du marché.",
                     "Pointure : indique la pointure UK inscrite sur la bottine ainsi que la pointure EU, et précise s'il "
                     "s'agit d'une conversion homme ou femme.",
                     "Envoi : pèse les bottines dans leur boîte avant de décider qui paie le port, car des bottines en cuir, "
                     "ce n'est pas léger."],
         "table": []},
    ],

    "kitchenaid-stand-mixer": [
        {"h2": "Les modèles KitchenAid et leur prix d'occasion",
         "paras": ["Le modèle compte plus que la couleur. Un Classic de 4,5 quarts est en bas de la fourchette, l'Artisan de "
                   "5 quarts au milieu, et les modèles Professional à bol relevable au-dessus.",
                   "Les chiffres ci-dessous sont des estimations. Ils viennent de guides de revente de 2026, pas d'un "
                   "relevé de ventes conclues, et les guides ne sont pas d'accord : l'un place un robot de 5 quarts "
                   "d'occasion typique à environ 130 $, d'autres un Artisan propre à 150 $ ou plus. Compare-les aux "
                   "ventes récentes de ton modèle exact."],
         "bullets": [],
         "table": [["Modèle", "Prix d'occasion typique (estimation)"],
                   ["Classic, 4,5 qt, tête inclinable", "$100–$180"],
                   ["Artisan, 5 qt, tête inclinable", "$150–$280"],
                   ["Professional 5 Plus / Professional 600, bol relevable", "$200–$350"],
                   ["Commercial ou 8 qt", "$350 et plus"],
                   ["K5-A ou K45 de l'époque Hobart (avant 1986)", "$150–$400, selon l'état"],
                   ["En panne, pour pièces", "$20–$80"]]},
        {"h2": "Comment savoir quel robot KitchenAid tu as",
         "paras": ["Commence par la façon dont le bol se fixe. Sur un modèle à tête inclinable, le haut bascule vers "
                   "l'arrière. Sur un modèle à bol relevable, la tête est fixe et c'est le bol qu'on monte jusqu'à elle. "
                   "Lis ensuite le numéro de modèle.",
                   "Mets la vitesse sur 0, débranche le robot et couche-le sur une serviette pliée. Les numéros de modèle "
                   "et de série sont sur un autocollant sous le socle."],
         "bullets": ["Classic : 4,5 quarts, tête inclinable, environ 22 lb.",
                     "Artisan : 5 quarts, tête inclinable, environ 23 lb.",
                     "Professional 5 Plus : 5 quarts, bol relevable, environ 30 lb.",
                     "Professional 600 : 6 quarts, bol relevable, environ 28 lb.",
                     "Artisan Mini : 3,5 quarts, tête inclinable, environ 16,5 lb."],
         "table": []},
        {"h2": "Comment dater un robot KitchenAid",
         "paras": ["L'année qui compte est 1986, quand Whirlpool a repris la marque à Hobart. KitchenAid emploie lui-même le "
                   "mot vintage pour les robots de l'époque Hobart, fabriqués avant 1986.",
                   "Les formats de numéro de série ont changé au fil des ans : prends ton propre décodage comme une "
                   "estimation. Pour une date sûre, KitchenAid demande de contacter le service client avec les numéros de "
                   "modèle et de série."],
         "bullets": ["Cherche le nom Hobart sur la bande de finition métallique autour de la tête. C'est utile quand "
                     "l'autocollant est effacé.",
                     "Sur certains robots Hobart, les trois premiers chiffres du numéro de série sont le jour de l'année et "
                     "les deux derniers l'année. Un numéro comme 10085 voudrait dire le 10 avril 1985.",
                     "Les numéros de série de l'époque Whirlpool comptent neuf caractères et commencent par W.",
                     "La couleur ne fait que resserrer la date. Harvest Wheat et Avocado sont arrivés en 1970, mais une "
                     "couleur pouvait rester en vente pendant des années.",
                     "Le K-45 date de 1969 et le K5A à bol relevable de 1941 : le nom du modèle seul te donne la date la "
                     "plus ancienne possible, pas l'année où le tien a été fabriqué."],
         "table": []},
        {"h2": "Ce qu'il faut vérifier, et ce que coûtent les réparations",
         "paras": ["Fais tourner le robot sur ses dix vitesses avec le bol en place, et écoute s'il grince ou siffle. Filme le "
                   "test et ajoute la vidéo ou un extrait à ton annonce si le site le permet.",
                   "De l'huile sur l'axe du batteur a souvent l'air plus grave qu'elle ne l'est. Ce peut être simplement de "
                   "la vieille graisse qui s'est séparée pendant le stockage. Un grincement, des engrenages foirés ou un "
                   "moteur qui ne démarre pas sont plus sérieux."],
         "bullets": ["Vis sans fin : la pièce coûte environ 19 $ et demande à un bricoleur 30 à 60 minutes, voire plus. Usée, "
                     "elle laisse le robot bloqué ou sans rotation.",
                     "Regraissage : environ 15 à 55 $ de fournitures si tu le fais toi-même. Un atelier spécialisé démarre "
                     "à 125 $, plus l'envoi.",
                     "Rénovation complète dans ce même atelier : 380 $ pour une tête inclinable, 400 $ pour un bol relevable "
                     "et 500 $ pour une machine de 1978 ou avant.",
                     "Réparation des engrenages ou de la transmission en atelier : environ 130 à 325 $, selon un guide des "
                     "coûts.",
                     "Prise d'accessoires : fais-la bouger. Trop de jeu est un signe d'usure.",
                     "Une rénovation complète peut coûter plus cher que le prix de vente d'un Artisan d'occasion : elle est "
                     "donc rarement rentable juste pour revendre."],
         "table": []},
        {"h2": "Où vendre un robot KitchenAid",
         "paras": ["C'est le poids qui décide. Les modèles domestiques pèsent d'environ 22 à 32 lb avant d'emballer le bol : "
                   "une vente locale en espèces est donc généralement la solution la plus simple."],
         "bullets": ["Leboncoin et Facebook Marketplace : pas de carton, pas d'envoi, et l'acheteur peut voir le robot "
                     "tourner.",
                     "eBay : ça vaut le coup d'emballer pour un robot de l'époque Hobart ou une couleur inhabituelle, dont "
                     "le bon acheteur peut être loin. Utilise deux cartons solides, et demande un devis d'envoi avec le "
                     "poids et les dimensions réels avant de fixer ton prix.",
                     "Accessoires en plus : pense à les vendre à part. Les guides placent un set de laminoirs à pâtes "
                     "d'occasion entre 50 et 100 $, et un hachoir ou un spiraliseur entre 20 et 40 $.",
                     "Compatibilité : KitchenAid indique que les accessoires qui se branchent sur la prise d'accessoires "
                     "vont sur tous ses robots, quel que soit leur âge. Les bols diffèrent selon les modèles : précise de "
                     "quel modèle vient ton bol."],
         "table": []},
    ],

    "maison-margiela-replica-sneakers": [
        {"h2": "Replica, c'est le nom, pas un avertissement",
         "paras": ["Maison Margiela appelle cette chaussure la Replica. La maison a une ligne Replica de pièces copiées sur "
                   "des pièces existantes, et cette basket copie la German Army Trainer, la chaussure d'entraînement de "
                   "l'armée allemande. Une paire authentique porte donc le mot Replica, et une annonce qui parle de "
                   "Replica n'avoue pas une contrefaçon.",
                   "Les acheteurs s'y perdent quand même, et certains la cherchent sous le nom de Margiela GAT. Mets "
                   "Maison Margiela, Replica et GAT dans ton titre, et précise dans la description que la paire est "
                   "authentique. Beaucoup d'autres marques vendent aussi des baskets de style GAT, qui se vendent une "
                   "fraction du prix de la Margiela."],
         "bullets": [],
         "table": []},
        {"h2": "Comment identifier tes Replica",
         "paras": ["La version basse en cuir blanc avec empiècements en daim et semelle en gomme est celle que la plupart "
                   "des gens connaissent. Elle existe aussi en montante, dans d'autres couleurs et en toile, et les "
                   "acheteurs cherchent chacune par son nom."],
         "bullets": ["Quatre points : quatre petits points de couture blancs à l'arrière du talon, la signature de la maison, "
                     "qu'on retrouve aussi sur ses vêtements.",
                     "Étiquette numérotée : l'étiquette Margiela liste les chiffres de 0 à 23, dont un est entouré. Pour "
                     "les chaussures, c'est le 22.",
                     "Made in Italy : les paires authentiques l'indiquent à l'intérieur de la chaussure. Vérifie-le avec la "
                     "pointure et l'étiquette.",
                     "Tige : cuir lisse avec empiècements en daim sur la paire classique. Indique les matières et la "
                     "couleur dans ton annonce.",
                     "Semelle : une semelle en gomme, qui fonce avec le temps comme toutes les semelles en gomme.",
                     "Pointure : Margiela utilise les pointures européennes. Donne la pointure inscrite sur la chaussure et "
                     "précise s'il s'agit d'un modèle homme ou femme."],
         "table": []},
        {"h2": "Ce qui fait baisser le prix",
         "paras": ["Le cuir blanc et la gomme montrent chaque kilomètre, et des acheteurs qui paient quelques centaines de "
                   "dollars regardent de près. Juge la paire à la lumière du jour, sous tous les angles."],
         "bullets": ["Plis sur l'avant et éraflures sur le cuir blanc.",
                     "Daim sale, feutré ou taché, difficile à nettoyer sans changer sa couleur.",
                     "Semelle en gomme foncée ou usée, surtout au talon.",
                     "Doublure du talon ou semelle intérieure usée, là où l'étiquette et la mention Made in Italy peuvent "
                     "s'effacer.",
                     "Ni boîte ni pochon : la paire se vend quand même, mais les acheteurs lui font moins confiance.",
                     "Des photos qui cachent les points du talon ou l'étiquette : les acheteurs imaginent le pire et "
                     "proposent moins."],
         "table": []},
        {"h2": "Comment estimer ce que valent tes Replica",
         "paras": ["Sur eBay, les prix demandés sont bien au-dessus des prix auxquels les paires se vendent : pars donc des "
                   "annonces vendues."],
         "bullets": ["Cherche les annonces vendues sur Grailed et eBay pour la même version : basse ou montante, mêmes "
                     "matières et même couleur.",
                     "Compare avec des paires dans le même état que la tienne, pas avec la paire la plus propre que tu "
                     "trouves.",
                     "Nettoie le cuir et la semelle, et brosse le daim, avant les photos.",
                     "Photographie les deux côtés, l'avant, les points du talon, les semelles, l'étiquette, la pointure et "
                     "la boîte.",
                     SNAP_PAIR],
         "table": []},
        {"h2": "Où vendre des Margiela Replica",
         "paras": ["Les baskets de créateur se vendent le mieux là où les acheteurs achètent déjà des vêtements de créateur."],
         "bullets": ["Vinted : présent en France et dans toute l'Europe, avec beaucoup d'acheteurs qui connaissent la "
                     "chaussure ; aucun frais de vente pour le vendeur.",
                     "Leboncoin : pour une vente en main propre près de chez toi, sans envoi.",
                     "Grailed : le principal site de revente pour les créateurs homme, et l'endroit naturel pour cette "
                     "paire.",
                     "eBay : le plus d'acheteurs, et l'endroit le plus simple pour vérifier à quel prix les paires se sont "
                     "vendues.",
                     "Depop : à essayer pour les paires propres dans les petites pointures et en couleur."],
         "table": []},
    ],

    "stone-island-hoodie": [
        {"h2": "Comment identifier ton sweat Stone Island",
         "paras": ["Stone Island est une marque italienne fondée en 1982, et son badge boussole est la raison pour laquelle "
                   "ses sweats se revendent bien. Le badge est boutonné sur la manche gauche : il peut donc être retiré, "
                   "perdu ou échangé, et c'est la première chose que regardent les acheteurs."],
         "bullets": ["Badge : l'écusson boussole sur la manche gauche, fixé par deux boutons. Sur la plupart des pièces, il "
                     "est vert et jaune ; certaines lignes, comme les pièces Ghost, ont un badge de la même couleur que le "
                     "vêtement.",
                     "Dos du badge : les acheteurs veulent le voir autant que le devant, alors photographie les deux.",
                     "Étiquette du col et étiquettes intérieures : les étiquettes intérieures portent la référence "
                     "article, la taille et les consignes d'entretien. Cherche la référence pour retrouver la pièce et sa "
                     "couleur.",
                     "Code d'authenticité : les pièces récentes ont un code Certilogo sur une étiquette intérieure, que "
                     "l'acheteur peut vérifier sur le site de Certilogo. Montre-le en photo.",
                     "Taille : indique la taille de l'étiquette et les mesures à plat, d'aisselle à aisselle et du haut "
                     "jusqu'au bas.",
                     "Junior : Stone Island Junior est la ligne enfant, et elle se vend moins cher que les tailles adulte."],
         "table": []},
        {"h2": "Ce qui fait baisser le prix",
         "paras": ["Beaucoup de sweats Stone Island sont teints en pièce, ce qui donne sa profondeur à la couleur et "
                   "explique aussi pourquoi elle passe au lavage. Compare la couleur avec l'intérieur d'une couture, là où "
                   "elle passe le moins."],
         "bullets": ["Badge manquant, ou badge auquel il manque un bouton : la plus grosse baisse de prix à elle seule.",
                     "Décoloration, surtout sur les épaules et aux poignets.",
                     "Bouloches et poignets et bas usés.",
                     "Taches, et trous dans la capuche ou la poche.",
                     "Étiquettes intérieures coupées ou effacées, qui rendent la pièce moins digne de confiance."],
         "table": []},
        {"h2": "Comment estimer ce que vaut ton sweat",
         "paras": ["Neuf, un sweat à capuche Stone Island coûte environ 300 à 450 $, et un sweat d'occasion en bon état se "
                   "vend bien en dessous. Pars des annonces vendues, pas des prix demandés."],
         "bullets": ["Cherche les annonces vendues sur Grailed, eBay et Vinted pour le même modèle et la même couleur.",
                     "Compare un sweat avec badge uniquement avec d'autres sweats avec badge.",
                     "Lave-le comme l'indique l'étiquette avant les photos, et boutonne le badge bien droit.",
                     "Photographie le devant, le dos, le badge des deux côtés, les étiquettes et le code d'authenticité.",
                     "Ou prends-le en photo avec SnapWorth pour obtenir une fourchette estimée, avec un niveau de confiance."],
         "table": []},
        {"h2": "Où vendre un sweat Stone Island",
         "paras": ["Stone Island a de nombreux fans en Europe et au Royaume-Uni : les sites avec des acheteurs européens lui "
                   "réussissent bien."],
         "bullets": ["Vinted : présent en France et dans toute l'Europe, avec beaucoup d'acheteurs de Stone Island ; aucun "
                     "frais de vente pour le vendeur.",
                     "Leboncoin : pour une vente en main propre près de chez toi, sans envoi.",
                     "Grailed : des acheteurs de mode homme de créateur, et un bon endroit pour vérifier les prix de vente.",
                     "eBay : le plus d'acheteurs, aux États-Unis et au Royaume-Uni.",
                     "Depop : à essayer pour les pièces propres dans des couleurs populaires."],
         "table": []},
    ],

    "nike-dunk-low": [
        {"h2": "Comment identifier tes Dunk Low",
         "paras": ["La Dunk est sortie en 1985 comme chaussure de basket universitaire, dessinée par Peter Moore, dans des "
                   "coloris assortis aux équipes des universités. Nike SB, la ligne skate de Nike, a commencé à faire des "
                   "Dunk en 2002, et les paires SB ne sont pas construites comme les sorties classiques.",
                   "Le code style sur l'étiquette de pointure te dit quelle paire tu as. La Panda noir et blanc, par "
                   "exemple, est la DD1391-100 en pointures homme."],
         "bullets": ["Étiquette de pointure : à l'intérieur de la languette, avec le code style, la pointure, le pays de "
                     "fabrication et une période de production. Elle doit correspondre à l'étiquette de la boîte.",
                     "Nike SB Dunk : une languette épaisse et rembourrée et le marquage Nike SB sur l'étiquette de la "
                     "languette. Beaucoup de sorties SB ont été produites en quantité limitée.",
                     "Paires femme : en pointures US, la femme a 1,5 de plus que l'homme, donc un 8.5 femme est un 7 homme. "
                     "Précise laquelle tu as, car les acheteurs filtrent dessus.",
                     "Paires enfant : les tailles grade school ont leurs propres codes style et se vendent moins cher que "
                     "les paires adulte.",
                     "Coloris : donne son nom tel que les acheteurs le connaissent, comme Panda, et précise s'il s'agit "
                     "d'une sortie classique ou limitée."],
         "table": []},
        {"h2": "Ce qui fait baisser le prix",
         "paras": ["La plupart des Dunk Low sur les sites de revente sont des sorties classiques : c'est donc l'état qui "
                   "départage une paire d'une autre."],
         "bullets": ["Plis sur l'avant : le défaut que les acheteurs regardent en premier.",
                     "Talons frottés et semelles extérieures usées.",
                     "Éraflures et taches sur le cuir, et jaunissement des semelles blanches.",
                     "Coutures effilochées sur le Swoosh ou le talon.",
                     "Boîte absente, ou étiquette de boîte qui ne correspond pas à l'étiquette de pointure.",
                     "Semelles intérieures sales et odeurs : ne remplace rien, mais nettoie ce que tu peux avant de "
                     "photographier la paire."],
         "table": []},
        {"h2": "Comment estimer ce que valent tes Dunk",
         "paras": ["La Panda et les autres coloris très souvent réassortis se vendent désormais sous leur prix neuf, tandis "
                   "que les SB et les paires limitées peuvent dépasser largement les fourchettes indiquées ici. Commence "
                   "par savoir dans quel groupe est la tienne."],
         "bullets": ["Cherche le code style de l'étiquette de pointure. Il distingue une sortie classique d'une paire limitée "
                     "ou SB qui lui ressemble.",
                     "Regarde les ventes récentes de ce code sur StockX ou GOAT pour les paires deadstock.",
                     "Pour une paire portée, compare avec les annonces vendues sur eBay pour des paires portées ; les "
                     "moyennes des paires neuves sont trop hautes.",
                     "Photographie les deux côtés, l'avant, le talon, les semelles, l'étiquette de pointure et l'étiquette "
                     "de la boîte.",
                     SNAP_PAIR],
         "table": []},
    ],

    "lululemon-align-leggings": [
        {"h2": "Comment savoir quel legging Align tu as",
         "paras": ["Les acheteurs cherchent par modèle, longueur d'entrejambe et coloris : trouve les trois avant de publier "
                   "ton annonce. L'essentiel figure sur les étiquettes à l'intérieur de la ceinture et dans la couture "
                   "latérale.",
                   "Les leggings Align sont faits en Nulu, le tissu doux et brossé de Lululemon. Si une paire te paraît "
                   "glissante ou compressive plutôt que toute douce, c'est sans doute un autre modèle, comme le Wunder "
                   "Under ou le Wunder Train, et il faut l'annoncer sous ce nom."],
         "bullets": ["Pastille de taille : une petite étiquette ronde à l'intérieur de la ceinture indique la taille. Elle se "
                     "coupe facilement par erreur, et les acheteurs remarquent quand elle manque.",
                     "Étiquette à code : la longue étiquette d'entretien à plusieurs pages dans la couture latérale porte "
                     "la référence du modèle, la composition et les consignes d'entretien. Les références femme commencent "
                     "par LW. Cherche ce numéro pour trouver le nom du modèle et sa saison.",
                     "Entrejambe : mesure de la couture de l'entrejambe jusqu'à l'ourlet. Les Align se vendent couramment "
                     "en 25 et 28 pouces, avec aussi des versions courtes et des versions longues ; indique l'entrejambe "
                     "mesuré, pas seulement celui de l'étiquette.",
                     "Poche de ceinture : les Align ont une petite poche cachée à l'intérieur de la ceinture, pour une carte "
                     "ou une clé.",
                     "Coloris : Lululemon donne un nom à ses coloris, et ce sont quelques teintes limitées ou arrêtées qui "
                     "font passer une paire au-dessus de la fourchette habituelle. Mets le nom du coloris dans ton titre si "
                     "tu le trouves."],
         "table": []},
        {"h2": "Ce qui fait baisser le prix d'un Align d'occasion",
         "paras": ["Le Nulu est doux parce qu'il est brossé, et c'est aussi pour ça qu'il bouloche. L'usure apparaît d'abord "
                   "là où le tissu frotte : vérifie ces zones à la lumière du jour avant de juger l'état."],
         "bullets": ["Bouloches à l'intérieur des cuisses, aux fesses et sur la ceinture : le défaut le plus courant, et la "
                     "première question des acheteurs.",
                     "Tissu aminci ou transparent : tends le fond sur ta main ou fais un test du squat devant une lumière. "
                     "Une paire devenue transparente se vend en bas de fourchette, si elle se vend.",
                     "Ceinture qui roule ou élastique détendu.",
                     "Décoloration, taches et fils tirés par un velcro ou des bijoux.",
                     "Pastille de taille absente ou étiquette à code coupée : la paire est plus difficile à identifier et "
                     "inspire moins confiance, donc elle se vend moins cher.",
                     "Poils d'animaux et peluches : le Nulu attire les deux. Passe un rouleau adhésif avant les photos."],
         "table": []},
        {"h2": "Comment estimer ce que vaut ton Align",
         "paras": ["La plupart des Align d'occasion se vendent une fraction de leur prix neuf : pars donc de ce que des paires "
                   "comme la tienne ont réellement rapporté."],
         "bullets": ["Identifie la paire : nom du modèle, entrejambe, taille et coloris, d'après les étiquettes.",
                     "Juge l'état honnêtement : comme neuf veut dire aucune bouloche et une opacité totale ; porté veut dire "
                     "des bouloches ou un amincissement visibles.",
                     "Compare les prix de vente, pas les prix demandés : sur eBay, filtre sur les annonces vendues pour le "
                     "même modèle et le même entrejambe.",
                     "Photographie la pastille de taille, l'étiquette à code, le fond et l'intérieur des cuisses. Des photos "
                     "nettes des étiquettes répondent à la question de l'authenticité avant même qu'on te la pose.",
                     "Ou prends-le en photo avec SnapWorth pour obtenir une fourchette estimée, avec un niveau de confiance."],
         "table": []},
    ],
}

FAQS = {
    "levis-501-vintage": [
        ("Un onglet rouge Big E veut-il dire que mon Levi's est ancien ?",
         "Sur un jean d'origine, oui : Levi's est passé au petit e en 1971. Mais les rééditions Levi's Vintage Clothing ont "
         "aussi un onglet Big E : vérifie les étiquettes d'entretien et les autres détails avant de parler de vintage."),
        ("Comment savoir ce que vaut mon Levi's vintage ?",
         "Date le jean grâce à l'onglet, au selvedge et aux étiquettes, mesure la taille et l'entrejambe à plat, et compare "
         "avec les annonces vendues sur eBay pour des jeans de la même époque et de la même taille."),
    ],
    "north-face-nuptse-700": [
        ("Je peux laver ma Nuptse avant de la vendre ?",
         "En général, oui. Suis l'étiquette d'entretien, utilise une lessive spéciale duvet et sèche-la en machine à basse "
         "température avec des balles de séchage pour défaire les paquets. Une veste propre et bien gonflante rend mieux en "
         "photo et se vend mieux."),
        ("Où se trouve la référence sur une veste The North Face ?",
         "Sur l'étiquette d'entretien à l'intérieur de la veste. Les références The North Face commencent par NF0A ; "
         "cherche-la pour confirmer le modèle et le coloris."),
    ],
    "coach-leather-handbag": [],
    "air-jordan-1": [
        ("Une Jordan 1 Mid se revend-elle aussi bien qu'une High ?",
         "Non. Les Mid sont produites en plus grand nombre et dans une forme différente de l'originale : elles se vendent "
         "généralement bien moins cher que les Retro High OG dans un coloris similaire."),
        ("Où se trouve le code style sur des Air Jordan 1 ?",
         "Sur l'étiquette de pointure à l'intérieur de la languette, et sur l'étiquette de la boîte. Il identifie la sortie "
         "exacte, et c'est elle qui fait le prix."),
    ],
    "adidas-samba": [
        ("Pourquoi la semelle en gomme de mes Samba jaunit-elle ?",
         "La gomme naturelle fonce et jaunit en s'oxydant, avec l'usure, le temps et la lumière : même des paires jamais "
         "portées changent de couleur. Montre bien la semelle sur tes photos."),
        ("Quelle différence entre la Samba OG et la Samba ADV ?",
         "La Samba OG est la chaussure classique, avec son renfort en T en daim et sa semelle en gomme. La Samba ADV est la "
         "version d'Adidas Skateboarding, conçue pour le skate. Elles ont des codes style différents et ne se vendent pas "
         "au même prix."),
    ],
    "le-creuset-dutch-oven": [],
    "dr-martens-1460-boots": [],
    "kitchenaid-stand-mixer": [],
    "maison-margiela-replica-sneakers": [
        ("Que signifient les quatre points sur les Margiela Replica ?",
         "C'est la signature de la maison. Les étiquettes Maison Margiela sont fixées par quatre points blancs, et sur la "
         "basket Replica, ces quatre points se voient à l'arrière du talon."),
        ("Que signifie le numéro 22 sur les chaussures Margiela ?",
         "L'étiquette Margiela liste les chiffres de 0 à 23, et celui qui est entouré indique la ligne à laquelle appartient "
         "la pièce. Le 22, ce sont les chaussures."),
    ],
    "stone-island-hoodie": [
        ("Je peux vérifier un code d'authenticité Stone Island ?",
         "Sur les pièces récentes, oui. Elles ont un code Certilogo sur une étiquette intérieure, qu'on peut vérifier sur le "
         "site de Certilogo. Les pièces plus anciennes n'en ont pas forcément : les acheteurs regardent alors le badge et "
         "les étiquettes."),
        ("Pourquoi mon sweat Stone Island a-t-il l'air délavé ?",
         "Beaucoup de sweats Stone Island sont teints en pièce, et la couleur passe avec les lavages et le soleil. Une légère "
         "décoloration place un sweat dans la ligne « Bon état » du tableau ; une forte décoloration, dans la ligne "
         "« Porté / délavé »."),
    ],
    "nike-dunk-low": [
        ("Quelle différence entre une Nike SB Dunk et une Dunk Low classique ?",
         "Les SB Dunk sont faites par la ligne skate de Nike, qui a commencé à produire des Dunk en 2002. Elles ont une "
         "languette épaisse et rembourrée et le marquage Nike SB, et beaucoup étaient des sorties limitées qui se vendent "
         "bien plus cher que les sorties classiques."),
        ("Les Dunk femme ont-elles une pointure différente des Dunk homme ?",
         "Oui. En pointures US, Nike compte 1,5 de plus pour la femme que pour l'homme : un 8.5 femme est donc un 7 homme. "
         "Précise dans l'annonce quel système de pointure utilise ta paire."),
    ],
    "lululemon-align-leggings": [
        ("Les leggings Lululemon Align d'occasion se vendent-ils bien ?",
         "Oui. Les paires dans des coloris classiques et sans bouloches partent le plus vite ; photographie la pastille de "
         "taille, l'étiquette à code et le fond pour que les acheteurs puissent en juger."),
        ("Les leggings Align boulochent-ils ?",
         "Ça peut arriver. Le Nulu est un tissu doux et brossé, et il bouloche là où il frotte, surtout à l'intérieur des "
         "cuisses et aux fesses. De légères bouloches placent une paire dans la ligne « Bon état » du tableau ; des "
         "bouloches marquées ou un tissu aminci, dans la ligne « Porté / bouloché »."),
    ],
}
