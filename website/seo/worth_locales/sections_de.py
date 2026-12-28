"""German long-form sections and extra FAQs for twelve /de/worth guides.

Translated from the English guides (guide_sections.SECTIONS and FAQS, and the
`sections` inline in build_seo.ITEMS for Coach, Dr. Martens, KitchenAid and
Le Creuset), in the shapes guide_sections uses; build_worth_i18n.deep() reads
them. Informal (du), as in de.py. Dollar figures are the English guide's own,
not converted. "Where to sell" is written for a seller in Germany: Kleinanzeigen
and Vinted first, US-only marketplaces dropped, and sentences that only hold in
the US (US fees, US-only programmes, the US warranty terms) left out.

`FAQS[slug]` follows de.ITEMS[slug]["faqs"] on the page and in its FAQPage
schema, so none of it repeats a question asked there.
"""

SNAP = "Oder mach ein Foto mit SnapWorth und erhalte eine geschätzte Spanne mit Angabe der Sicherheit."

SECTIONS = {
    "lululemon-align-leggings": [
        {"h2": "Welche Align-Leggings du hast",
         "paras": ["Käufer suchen nach Modell, Beinlänge und Farbe, also finde alle drei heraus, bevor du inserierst. Das "
                   "meiste steht auf den Etiketten innen im Bund und in der Seitennaht.",
                   "Align-Leggings sind aus Nulu, dem weichen, angerauten Stoff von Lululemon. Fühlt sich ein Paar glatt "
                   "oder eher komprimierend an statt butterweich, ist es wahrscheinlich ein anderes Modell, etwa Wunder "
                   "Under oder Wunder Train, und sollte unter diesem Namen inseriert werden."],
         "bullets": ["Größenpunkt: Ein kleines rundes Etikett innen im Bund zeigt die Größe. Es ist schnell aus Versehen "
                     "abgeschnitten, und Käufer merken, wenn es fehlt.",
                     "Rip-Tag: Das lange, mehrseitige Pflegeetikett in der Seitennaht trägt die Artikelnummer, die "
                     "Materialangabe und die Pflegehinweise. Artikelnummern für Damen beginnen mit LW. Such nach der "
                     "Nummer, um Modellname und Saison zu finden.",
                     "Beinlänge: Miss vom Schritt bis zum Saum. Align-Pants gibt es meist mit 25 und 28 Zoll Innenbeinlänge, "
                     "dazu kürzere Crops und längere Tall-Längen; gib die gemessene Länge an, nicht nur die vom Etikett.",
                     "Bundtasche: Align-Pants haben innen im Bund eine kleine versteckte Tasche für Karte oder Schlüssel.",
                     "Farbe: Lululemon gibt seinen Farben Namen, und ein paar limitierte oder ausgelaufene Farbtöne heben "
                     "ein Paar über die übliche Spanne. Schreib den Farbnamen in den Titel, wenn du ihn findest."],
         "table": []},
        {"h2": "Was den Preis gebrauchter Aligns drückt",
         "paras": ["Nulu ist weich, weil der Stoff angeraut ist, und genau deshalb bildet er Knötchen. Abnutzung zeigt sich "
                   "zuerst dort, wo der Stoff reibt. Prüf diese Stellen bei Tageslicht, bevor du den Zustand einschätzt."],
         "bullets": ["Knötchen an den Innenseiten der Oberschenkel, am Po und am Bund: der häufigste Mangel und das Erste, "
                     "wonach Käufer fragen.",
                     "Dünner oder durchscheinender Stoff: Zieh den Po-Bereich über deine Hand oder mach vor einer Lampe den "
                     "Kniebeugen-Test. Ein Paar, das blickdurchlässig geworden ist, verkauft sich am unteren Ende der Spanne, "
                     "wenn überhaupt.",
                     "Ein Bund, der sich einrollt, oder ausgeleierter Gummi.",
                     "Ausbleichen, Flecken und Ziehfäden von Klettverschlüssen oder Schmuck.",
                     "Fehlender Größenpunkt oder abgeschnittenes Rip-Tag: Das Paar ist schwerer zu bestimmen und schwerer zu "
                     "vertrauen, also bringt es weniger.",
                     "Tierhaare und Fussel: Nulu zieht beides an. Geh vor dem Fotografieren mit der Fusselrolle drüber."],
         "table": []},
        {"h2": "So findest du heraus, was deine Aligns wert sind",
         "paras": ["Die meisten gebrauchten Aligns verkaufen sich für einen Bruchteil des Neupreises. Geh deshalb davon aus, "
                   "was Paare wie deins tatsächlich gebracht haben."],
         "bullets": ["Bestimm das Paar: Modellname, Beinlänge, Größe und Farbe, laut Etiketten.",
                     "Schätz den Zustand ehrlich ein: Wie neu heißt keine Knötchen und voll blickdicht; getragen heißt "
                     "sichtbare Knötchen oder dünner Stoff.",
                     "Vergleiche Verkaufspreise, nicht Angebotspreise: Filtere bei eBay nach verkauften Artikeln mit "
                     "demselben Modell und derselben Beinlänge.",
                     "Fotografiere Größenpunkt, Rip-Tag, Po und Innenseiten der Oberschenkel. Klare Fotos der Etiketten "
                     "beantworten die Echtheitsfrage, bevor ein Käufer sie stellt.",
                     SNAP],
         "table": []}],

    "levis-501-vintage": [
        {"h2": "Wie alt deine Levi's 501 sind",
         "paras": ["Ein paar Details an Tab, Nähten, Knopf und Etiketten ordnen eine 501 einer Epoche zu, und für die Epoche "
                   "zahlen Vintage-Käufer. Lies sie zusammen: Jedes einzelne kann für sich allein in die Irre führen.",
                   "Levi's bringt alte 501 außerdem als Neuauflagen in der Linie Levi's Vintage Clothing heraus. Sie "
                   "kopieren die alten Details sehr genau und verkaufen sich gut, sind aber kein echtes Vintage. Prüf also "
                   "die Etiketten, bevor du ein Paar Vintage nennst."],
         "bullets": ["Rotes Tab: Steht darauf LEVI'S in Großbuchstaben, das Big E, wurde das Paar vor 1971 gefertigt. Danach "
                     "steht auf dem Tab Levi's mit kleinem e.",
                     "Selvedge: Dreh die Jeans auf links und sieh dir die Außennaht an. Eine saubere Webkante mit roter Linie "
                     "ist Redline-Selvedge, verwendet bei 501 bis Anfang der 1980er.",
                     "Patch hinten: In den 1950ern lösten Patches aus Papier oder Karton die Lederpatches ab. Ein Lederpatch "
                     "an einem Originalpaar deutet also auf ein frühes Paar hin.",
                     "Oberer Knopf: Auf der Rückseite des oberen Knopfs ist eine Nummer eingeprägt. Sie steht für die Fabrik, "
                     "und Sammler erkennen daran, wo ein Paar gefertigt wurde.",
                     "Pflegeetiketten: Paare ab den 1970ern haben innen eingenähte Pflegeetiketten. Die meisten Paare mit "
                     "Made in USA auf dem Etikett stammen von vor 2003, als Levi's seine letzten Fabriken in den USA "
                     "schloss; ein paar spätere Premium-Linien wurden aber auch in den USA gefertigt, also achte auch auf "
                     "die anderen Hinweise.",
                     "Farbe des Tabs: Eine 501 trägt das rote Tab. Ein oranges Tab gehört zu einer anderen Levi's-Linie."],
         "table": []},
        {"h2": "Was den Preis drückt",
         "paras": ["Vintage-Denim verzeiht viel. Fades, ehrliche Gebrauchsspuren und alte Reparaturen gehören zu dem, was "
                   "Käufer wollen; Schäden, die ein Paar untragbar machen, nicht."],
         "bullets": ["Durchgescheuerter Schritt und Löcher am Po: der häufigste ernste Mangel an getragenen 501.",
                     "Geänderte Paare: Ein enger gemachter Bund oder ein gekürzter Saum ändert die Maße, nach denen Käufer "
                     "filtern. Schreib es ins Inserat.",
                     "Flecken, Farbe und Bleichflecken, außer sie gehören zu einem Look, den Käufer suchen.",
                     "Fehlende oder verblasste Etiketten: Das Paar ist schwerer zu datieren und damit schwerer als Vintage "
                     "zu bepreisen.",
                     "Ausgeleierte oder abgerissene Gürtelschlaufen und Knopflöcher.",
                     "Falsche Maße: Vintage-501 fallen nach Jahren in der Wäsche oft kleiner aus als die Etikettgröße. Gib "
                     "Bundweite und Innenbeinlänge flach gemessen an."],
         "table": []},
        {"h2": "So findest du heraus, was deine 501 wert sind",
         "paras": ["Erst die Epoche, dann der Zustand, dann die Größe. Ein Paar Made in USA in gängiger Größe und gutem "
                   "Zustand liegt in der Vintage-Zeile der Tabelle oben; ein Paar mit Big E oder Selvedge kann deutlich "
                   "darüber gehen."],
         "bullets": ["Datier das Paar anhand von Tab, Selvedge, Patch und Etiketten wie oben beschrieben.",
                     "Miss den Bund oben flach liegend und verdopple den Wert, dann die Innenbeinlänge vom Schritt bis zum "
                     "Saum.",
                     "Vergleiche bei eBay verkaufte Angebote, gefiltert nach verkauften Artikeln, für dieselbe Epoche und "
                     "dieselben Maße.",
                     "Fotografiere Tab, Patch hinten, Knopfrückseite, Pflegeetikett und ein vorhandenes Selvedge aus der "
                     "Nähe.",
                     SNAP],
         "table": []}],

    "air-jordan-1": [
        {"h2": "High, Mid oder Low: welchen Air Jordan 1 du hast",
         "paras": ["Der Air Jordan 1 kam 1985 heraus, entworfen von Peter Moore als erster Signature-Schuh von Michael "
                   "Jordan. Die Colorways Chicago, Bred und Royal stammen aus dieser ersten Serie, und ihre Neuauflagen "
                   "gehören zu den gefragtesten Paaren.",
                   "Nach dem Colorway bewegt die Version den Preis am stärksten. Retro High OG, gebaut in der ursprünglichen "
                   "hohen Form, bringen am meisten; Mids bringen deutlich weniger."],
         "bullets": ["Retro High OG: ein Nike-Air-Label auf der Zunge und das Wings-Logo am Schaft. Viele tragen Style-Codes, "
                     "die mit 555088 beginnen.",
                     "Mid: ein niedrigerer Schaft und ein Jumpman-Logo auf der Zunge. Viele tragen Style-Codes, die mit 554724 "
                     "beginnen.",
                     "Low: ein flacher Schuh, in großen Stückzahlen in General-Release-Colorways verkauft.",
                     "Größenetikett: innen an der Zunge, mit Style-Code, Größe, Herstellungsland und einem Produktionszeitraum. "
                     "Der Style-Code sollte zum Etikett auf dem Karton passen.",
                     "Nenn den Colorway so, wie Käufer ihn kennen, etwa Chicago, Bred oder Royal, und das Jahr des Release, "
                     "wenn du es weißt."],
         "table": []},
        {"h2": "Was den Preis drückt",
         "paras": ["Jordan 1 sind Lederschuhe mit Cupsole, und die Abnutzung zeigt sich an vorhersehbaren Stellen. Beurteile "
                   "sie bei Tageslicht und fotografiere jede dieser Stellen."],
         "bullets": ["Knicke quer über der Zehenbox: Fast jedes getragene Paar hat welche, und tiefe Knicke schieben ein Paar "
                     "Richtung getragen.",
                     "Abgeschliffene Ferse und abgelaufene Laufsohlen.",
                     "Vergilbte Zwischensohlen und abgeplatzte Farbe an der Zwischensohle.",
                     "Schrammen, Flecken und rissiges Leder, besonders bei älteren Paaren.",
                     "Ein fehlender oder beschädigter Karton, oder ein Karton, dessen Etikett nicht zu den Schuhen passt.",
                     "Ausgetauschte Schnürsenkel oder Einlegesohlen: Leg die originalen dazu, wenn du sie noch hast."],
         "table": []},
        {"h2": "So findest du heraus, was deine Jordan 1 wert sind",
         "paras": ["Zwei Paare, die gleich aussehen, können Hunderte Dollar auseinanderliegen. Bepreise sie deshalb nach dem "
                   "genauen Release, nicht nach dem Modellnamen."],
         "bullets": ["Such nach dem Style-Code vom Größenetikett. Er verrät dir den genauen Release, und nach dem richtet sich "
                     "der Preis.",
                     "Prüf für Deadstock-Paare die letzten Verkäufe dieses Codes auf StockX oder GOAT.",
                     "Vergleiche ein getragenes Paar mit verkauften eBay-Angeboten getragener Paare desselben Release; die "
                     "Durchschnittswerte der Marktplätze beschreiben neue Paare.",
                     "Fotografiere beide Seiten, die Ferse, die Sohlen, das Größenetikett, das Wings-Logo und das Etikett "
                     "auf dem Karton.",
                     SNAP],
         "table": []}],

    "nike-dunk-low": [
        {"h2": "Welche Dunk Low du hast",
         "paras": ["Der Dunk kam 1985 als College-Basketballschuh heraus, entworfen von Peter Moore, in Colorways passend zu "
                   "den Teams der Universitäten. Nike SB, die Skateboard-Linie, baut seit 2002 Dunks, und SB-Paare sind "
                   "anders gebaut als General Releases.",
                   "Der Style-Code auf dem Größenetikett verrät dir, welches Paar du hast. Der schwarz-weiße Panda zum "
                   "Beispiel ist in Herrengrößen DD1391-100."],
         "bullets": ["Größenetikett: innen an der Zunge, mit Style-Code, Größe, Herstellungsland und einem "
                     "Produktionszeitraum. Es sollte zum Etikett auf dem Karton passen.",
                     "Nike SB Dunk: eine dicke, gepolsterte Zunge und Nike-SB-Branding auf dem Zungenlabel. Viele SB-Releases "
                     "kamen in limitierter Stückzahl.",
                     "Damenpaare: In US-Größen liegen Damengrößen 1,5 über den Herrengrößen, eine US-Damen-8,5 ist also eine "
                     "US-Herren-7. Gib an, was du hast, denn Käufer filtern danach.",
                     "Kinderpaare: Grade-School-Größen haben eigene Style-Codes und bringen weniger als Paare für Erwachsene.",
                     "Colorway: Nenn ihn so, wie Käufer ihn kennen, etwa Panda, und sag, ob es ein General Release oder ein "
                     "limitierter ist."],
         "table": []},
        {"h2": "Was den Preis drückt",
         "paras": ["Die meisten Dunk Low auf Wiederverkaufsplattformen sind General Releases, also unterscheidet vor allem "
                   "der Zustand ein Paar vom nächsten."],
         "bullets": ["Knicke an der Zehenbox: der Mangel, auf den Käufer zuerst schauen.",
                     "Abgeschliffene Ferse und abgelaufene Laufsohlen.",
                     "Schrammen und Flecken auf dem Leder und vergilbte weiße Sohlen.",
                     "Ausfransende Nähte am Swoosh oder an der Ferse.",
                     "Ein fehlender Karton, oder ein Kartonetikett, das nicht zum Größenetikett passt.",
                     "Schmutzige Einlegesohlen und Geruch: Tausch nichts aus, aber reinige, was geht, bevor du das Paar "
                     "fotografierst."],
         "table": []},
        {"h2": "So findest du heraus, was deine Dunks wert sind",
         "paras": ["Der Panda und andere oft nachproduzierte Colorways werden inzwischen unter dem Neupreis gehandelt, während "
                   "SB- und limitierte Paare weit über den Spannen hier liegen können. Finde zuerst heraus, zu welcher "
                   "Gruppe deins gehört."],
         "bullets": ["Such nach dem Style-Code vom Größenetikett. Er trennt einen General Release von einem limitierten oder "
                     "SB-Paar, das ähnlich aussieht.",
                     "Prüf für Deadstock-Paare dieses Codes die letzten Verkäufe auf StockX oder GOAT.",
                     "Vergleiche ein getragenes Paar mit verkauften eBay-Angeboten getragener Paare; Durchschnittswerte für "
                     "neue Paare sind zu hoch.",
                     "Fotografiere beide Seiten, die Zehenbox, die Ferse, die Sohlen, das Größenetikett und das Etikett auf "
                     "dem Karton.",
                     SNAP],
         "table": []}],

    "adidas-samba": [
        {"h2": "Welchen Samba du hast",
         "paras": ["Der Samba stammt aus der Zeit um 1950, als Adidas ihn als Fußballschuh für harten und gefrorenen Boden "
                   "baute. Daraus wurde ein Schuh für Tribüne und Straße, und der Samba OG, mit T-förmiger Wildlederkappe "
                   "an der Spitze und Gummisohle, ist die Version, die heute die meisten wollen.",
                   "Mehrere Schuhe tragen den Namen Samba, und sie bringen nicht dasselbe. Prüf den Style-Code auf dem "
                   "Zungenetikett, bevor du inserierst."],
         "bullets": ["Samba OG: Obermaterial aus Leder, T-Kappe aus Wildleder, Gummisohle und Samba in goldener Schrift an der "
                     "Seite. Das klassische weiße Paar ist B75806, das klassische schwarze B75807.",
                     "Samba ADV: die Version von Adidas Skateboarding, gebaut zum Skaten.",
                     "Samba XLG, Decon und andere Versionen: neuere Varianten mit eigenen Style-Codes. Nenn die Version im "
                     "Titel, denn Käufer suchen danach.",
                     "Kollaborationen: Paare mit Designern wie Wales Bonner tragen deren Branding und bringen mehr als die "
                     "Spannen hier.",
                     "Zungenetikett: zeigt Style-Code, Größe und Herstellungsland. Es sollte zum Etikett auf dem Karton "
                     "passen."],
         "table": []},
        {"h2": "Was den Preis drückt",
         "paras": ["Genau die Teile, die einen Samba zum Samba machen, nutzen sich ab: die Wildlederkappe, die Gummisohle und "
                   "die Streifen."],
         "bullets": ["Nachgedunkelte oder vergilbte Gummisohle: Naturgummi oxidiert mit der Zeit und unter Licht, deshalb "
                     "ändern auch ungetragene Paare ihre Farbe.",
                     "Abgeschabtes oder plattgedrücktes Wildleder an der T-Kappe.",
                     "Knicke quer über der Lederspitze und Abnutzung an der Ferse.",
                     "Sich lösende Streifen und lose Nähte.",
                     "Abgelaufenes Profil an der Ferse, was sich bei der dünnen Sohle schnell zeigt.",
                     "Kein Karton, oder ein Karton, dessen Etikett nicht zum Zungenetikett passt."],
         "table": []},
        {"h2": "So findest du heraus, was deine Sambas wert sind",
         "paras": ["Die klassischen OG in Schwarz und Weiß werden in großen Stückzahlen gebaut, also folgt der Preis eng dem "
                   "Zustand. Limitierte Farben und Kollaborationen folgen dagegen der Nachfrage."],
         "bullets": ["Such nach dem Style-Code vom Zungenetikett.",
                     "Prüf für Deadstock-Paare dieses Codes die letzten Verkäufe auf StockX.",
                     "Vergleiche ein getragenes Paar mit verkauften Angeboten getragener Paare auf Depop und eBay.",
                     "Bürste das Wildleder und wisch Leder und Sohle ab, bevor du fotografierst, und zeig die Spitze, die "
                     "Sohle und das Zungenetikett aus der Nähe.",
                     SNAP],
         "table": []}],

    "north-face-nuptse-700": [
        {"h2": "Welche Nuptse du hast",
         "paras": ["The North Face hat die Nuptse 1992 zum ersten Mal gebaut. Die Jacke, die heute auf den meisten "
                   "Wiederverkaufsplattformen auftaucht, ist die 1996 Retro Nuptse, eine Neuauflage der Version aus der "
                   "Mitte der 90er, gefüllt mit 700er Gänsedaunen und aus glänzendem Ripstop-Nylon.",
                   "Die 700 im Namen ist die Bauschkraft (Fill Power) der Daunen, ein Maß dafür, wie stark sie sich "
                   "aufplustern. Die Kapuze lässt sich im Kragen verstauen; eine Nuptse, die scheinbar keine Kapuze hat, "
                   "hat sie also vielleicht nur weggepackt."],
         "bullets": ["Pflegeetikett: innen in der Jacke. Es zeigt die Style-Nummer, die mit NF0A beginnt, die Füllung und "
                     "den Stoff. Such nach der Style-Nummer, um das genaue Modell und die Farbe zu finden.",
                     "Daunenetikett: The North Face lässt seine Daunen nach dem Responsible Down Standard zertifizieren, und "
                     "das Etikett sagt das.",
                     "Logos: ein gesticktes Logo links auf der Brust und eins hinten auf der rechten Schulter. Bei einer "
                     "echten Jacke sind die Buchstaben scharf, gleichmäßig verteilt und laufen nicht ineinander.",
                     "Damen-, Kinder- und Westenversionen: Jede hat ihre eigene Style-Nummer. Gib an, was du hast.",
                     "Vintage-Jacken aus den 1990ern: Ältere Etiketten und Farben locken Sammler. Fotografiere das Etikett, "
                     "wenn die Jacke alt ist."],
         "table": []},
        {"h2": "Was den Preis drückt",
         "paras": ["Eine Nuptse ist so viel wert wie ihre Daunen. Prüf Bauschkraft und Außenstoff, bevor du den Zustand "
                   "einschätzt."],
         "bullets": ["Platte oder verklumpte Daunen: Schüttel die Jacke und achte auf leere Kammern. Eine Wäsche und ein "
                     "Durchgang im Trockner bei niedriger Temperatur mit Trocknerbällen bringt die Bauschkraft oft zurück.",
                     "Federn, die durchstechen oder aus den Nähten kommen.",
                     "Risse, Brandlöcher und Flicken auf dem Nylon.",
                     "Schmutz und Glanzstellen an Bündchen, Kragen und Saum, wo der Stoff Hautfett aufnimmt.",
                     "Klemmende oder kaputte Reißverschlüsse und fehlende Zipper.",
                     "Ausbleichen, besonders bei schwarzen Jacken."],
         "table": []},
        {"h2": "So findest du heraus, was deine Nuptse wert ist",
         "paras": ["Fälschungen sind häufig, deshalb hängt der Preis einer gebrauchten Nuptse genauso davon ab, wie gut dein "
                   "Inserat zeigt, dass sie echt ist, wie vom Zustand."],
         "bullets": ["Such die Style-Nummer vom Pflegeetikett zusammen mit dem Wort sold.",
                     "Vergleiche verkaufte Angebote auf eBay, Grailed und Depop für dasselbe Modell, dieselbe Farbe und "
                     "Größe.",
                     "Fotografiere beide Logos, das Pflegeetikett, das Daunenetikett, die Zipper und alle "
                     "Gebrauchsspuren.",
                     "Inseriere ab Oktober, wenn die Suchanfragen der Käufer vor dem Winter zu steigen beginnen.",
                     SNAP],
         "table": []}],

    "maison-margiela-replica-sneakers": [
        {"h2": "Replica ist der Name, keine Warnung",
         "paras": ["Maison Margiela nennt diesen Schuh Replica. Das Haus hat eine Replica-Linie mit Stücken, die bestehenden "
                   "nachempfunden sind, und der Sneaker kopiert den German Army Trainer, den Trainingsschuh der "
                   "Bundeswehr. Auf einem echten Paar steht also Replica, und ein Inserat, das ihn Replica nennt, gibt "
                   "keine Fälschung zu.",
                   "Käufer sind trotzdem oft verwirrt, und manche suchen ihn als Margiela GAT. Schreib Maison Margiela, "
                   "Replica und GAT in den Titel und in die Beschreibung, dass das Paar echt ist. Viele andere Marken "
                   "verkaufen ebenfalls Trainer im GAT-Stil, und die bringen nur einen Bruchteil des Margiela-Paars."],
         "bullets": [],
         "table": []},
        {"h2": "Welche Replicas du hast",
         "paras": ["Der Low-Top aus weißem Leder mit Wildlederflächen und Gummisohle ist die Version, die die meisten kennen. "
                   "Es gibt ihn auch als High-Top, in anderen Farben und aus Canvas, und Käufer suchen jede Version mit "
                   "Namen."],
         "bullets": ["Vier Stiche: vier kurze weiße Stiche hinten an der Ferse, das Erkennungszeichen des Hauses, das auch "
                     "auf seiner Kleidung auftaucht.",
                     "Nummernetikett: Margielas Etikett listet die Zahlen 0 bis 23, eine davon eingekreist. Bei Schuhen ist "
                     "es die 22.",
                     "Made in Italy: Echte Paare tragen das innen im Schuh. Gleich es mit der Größe und dem Etikett ab.",
                     "Obermaterial: Glattleder mit Wildlederflächen beim klassischen Paar. Nenn Material und Farbe im "
                     "Inserat.",
                     "Sohle: eine Sohle aus Naturgummi, die wie jede Gummisohle mit der Zeit nachdunkelt.",
                     "Größe: Margiela verwendet europäische Größen. Gib die Größe aus dem Schuh an und ob es ein Herren- "
                     "oder Damenpaar ist."],
         "table": []},
        {"h2": "Was den Preis drückt",
         "paras": ["Weißes Leder und Gummi zeigen jeden Kilometer, und Käufer, die ein paar hundert Dollar ausgeben, schauen "
                   "genau hin. Beurteile das Paar bei Tageslicht und von allen Seiten."],
         "bullets": ["Knicke quer über der Spitze und Schrammen auf dem weißen Leder.",
                     "Schmutziges, verfilztes oder fleckiges Wildleder, das sich kaum reinigen lässt, ohne die Farbe zu "
                     "verändern.",
                     "Eine nachgedunkelte oder abgelaufene Gummisohle, besonders an der Ferse.",
                     "Abgenutztes Fersenfutter oder abgenutzte Einlegesohle, wo sich Etikett und Made-in-Italy-Schriftzug "
                     "abreiben können.",
                     "Kein Karton und kein Staubbeutel: Das Paar verkauft sich trotzdem, aber Käufer vertrauen ihm weniger.",
                     "Fotos, auf denen die Fersenstiche oder das Etikett fehlen: Käufer gehen vom Schlimmsten aus und bieten "
                     "weniger."],
         "table": []},
        {"h2": "So findest du heraus, was deine Replicas wert sind",
         "paras": ["Die Angebotspreise auf eBay liegen deutlich über dem, wofür Paare tatsächlich weggehen. Fang deshalb bei "
                   "verkauften Angeboten an."],
         "bullets": ["Such verkaufte Angebote auf Grailed und eBay für dieselbe Version: Low- oder High-Top, dieselben "
                     "Materialien und dieselbe Farbe.",
                     "Vergleiche mit Paaren im selben Zustand wie deins, nicht mit dem saubersten Paar, das du findest.",
                     "Reinige Leder und Sohle und bürste das Wildleder, bevor du fotografierst.",
                     "Fotografiere beide Seiten, die Spitze, die Fersenstiche, die Sohlen, das Etikett, die Größe und den "
                     "Karton.",
                     SNAP],
         "table": []},
        {"h2": "Wo du Margiela Replicas verkaufst",
         "paras": ["Designer-Sneaker verkaufen sich am besten dort, wo Käufer ohnehin Designerkleidung suchen."],
         "bullets": ["Vinted: in Europa und Großbritannien, mit vielen Käufern, die den Schuh kennen. Du zahlst als "
                     "Verkäufer keine Verkaufsgebühr; den Käuferschutz zahlt der Käufer.",
                     "Kleinanzeigen: viele Käufer in Deutschland, mit Abholung vor Ort oder Versand.",
                     "Grailed: die wichtigste Wiederverkaufsplattform für Designer-Menswear und das natürliche Zuhause für "
                     "dieses Paar.",
                     "eBay: die meisten Käufer und der einfachste Ort, um zu prüfen, was Paare gebracht haben.",
                     "Depop: einen Versuch wert für saubere Paare in kleineren Größen und in Farbe."],
         "table": []}],

    "stone-island-hoodie": [
        {"h2": "Welchen Stone Island Hoodie du hast",
         "paras": ["Stone Island ist ein italienisches Label, gegründet 1982, und sein Kompass-Badge ist der Grund, warum "
                   "sich seine Sweatshirts gut weiterverkaufen. Das Badge ist am linken Ärmel angeknöpft, kann also "
                   "abgenommen, verloren oder ausgetauscht werden, und Käufer schauen es sich vor allem anderen an."],
         "bullets": ["Badge: der Kompass-Patch am linken Ärmel, mit zwei Knöpfen befestigt. Bei den meisten Stücken ist er "
                     "grün und gelb; manche Linien, etwa die Ghost-Stücke, haben ein Badge in der Farbe des Teils.",
                     "Rückseite des Badges: Käufer wollen sie genauso sehen wie die Vorderseite, also fotografiere beide.",
                     "Nackenetikett und Innenetiketten: Die Innenetiketten tragen die Artikelnummer, die Größe und die "
                     "Pflegehinweise. Such nach der Artikelnummer, um Stück und Farbe zu finden.",
                     "Echtheitscode: Neuere Stücke haben innen ein Etikett mit einem Certilogo-Code, den ein Käufer auf der "
                     "Website von Certilogo prüfen kann. Zeig ihn auf einem Foto.",
                     "Größe: Gib die Etikettgröße an und die flach gemessenen Maße, von Achsel zu Achsel und von oben bis "
                     "zum Saum.",
                     "Junior: Stone Island Junior ist die Kinderlinie und bringt weniger als Erwachsenengrößen."],
         "table": []},
        {"h2": "Was den Preis drückt",
         "paras": ["Viele Stone-Island-Sweatshirts sind stückgefärbt. Das gibt der Farbe ihre Tiefe und ist auch der Grund, "
                   "warum sie beim Waschen verblasst. Vergleiche die Farbe mit der Innenseite einer Naht, wo sie am "
                   "wenigsten ausbleicht."],
         "bullets": ["Ein fehlendes Badge oder ein Badge, dem ein Knopf fehlt: der größte einzelne Preisabschlag.",
                     "Ausbleichen, besonders über den Schultern und an den Bündchen.",
                     "Knötchen und abgenutzte Bündchen und Säume.",
                     "Flecken und Löcher in Kapuze oder Tasche.",
                     "Abgeschnittene oder verblasste Innenetiketten, die das Stück weniger vertrauenswürdig machen."],
         "table": []},
        {"h2": "So findest du heraus, was dein Hoodie wert ist",
         "paras": ["Neu kostet ein Stone Island Hoodie ungefähr $300 bis $450, und ein gebrauchter in gutem Zustand bringt "
                   "deutlich weniger. Fang bei verkauften Angeboten an, nicht bei Angebotspreisen."],
         "bullets": ["Such verkaufte Angebote auf Grailed, eBay und Vinted für dasselbe Modell und dieselbe Farbe.",
                     "Vergleiche Hoodies mit Badge nur mit anderen mit Badge.",
                     "Wasch ihn vor dem Fotografieren so, wie es das Pflegeetikett sagt, und knöpf das Badge gerade an.",
                     "Fotografiere die Vorderseite, die Rückseite, das Badge von beiden Seiten, die Etiketten und den "
                     "Echtheitscode.",
                     SNAP],
         "table": []},
        {"h2": "Wo du einen Stone Island Hoodie verkaufst",
         "paras": ["Stone Island hat in Europa und Großbritannien eine große Fangemeinde, deshalb funktionieren Plattformen "
                   "mit europäischen Käufern gut."],
         "bullets": ["Vinted: in Europa und Großbritannien, mit vielen Stone-Island-Käufern. Du zahlst als Verkäufer keine "
                     "Verkaufsgebühr; den Käuferschutz zahlt der Käufer.",
                     "Kleinanzeigen: viele Käufer in Deutschland, mit Abholung vor Ort oder Versand.",
                     "Grailed: Käufer von Designer-Menswear und ein guter Ort, um Verkaufspreise zu prüfen.",
                     "eBay: die meisten Käufer, in den USA und in Großbritannien.",
                     "Depop: einen Versuch wert für saubere Stücke in beliebten Farben."],
         "table": []}],

    "coach-leather-handbag": [
        {"h2": "Coach-Modelle und was sie gebraucht bringen",
         "paras": ["Die meisten gebrauchten Coach-Taschen verkaufen sich im Bereich $40–$150, aber das Modell zählt mehr als "
                   "das Logo. Ältere Taschen ganz aus Leder und ein paar aktuelle Lederlinien bringen deutlich mehr, "
                   "Signature-Canvas- und Outlet-Stücke meist weniger. Das sind typische US-Preise für vollständige Taschen "
                   "in gutem Zustand; ausgezeichnete Exemplare und gefragte Farben liegen am oberen Ende.",
                   "Aktuelle Modelle wie Tabby und Rogue sind die Ausnahme von der Gesamtspanne: Es sind neuere Ledertaschen "
                   "zum vollen Preis, deshalb bringen sie mehr als die meisten Vintage-Coach."],
         "bullets": [],
         "table": [("Modell", "Typischer Gebrauchtpreis"),
                   ("Rogue (aktuell, Leder)", "$300–$650"),
                   ("Tabby 20 / Tabby 26 (aktuell)", "$90–$220"),
                   ("Bonnie-Cashin-Ära (1962–1974)", "$175–$600+"),
                   ("Vintage Willis", "$80–$200"),
                   ("Vintage Court Bag", "$50–$150 (restauriert bis etwa $200)"),
                   ("Signature-C-Canvas (2000er)", "$20–$60"),
                   ("Outlet-Modelle", "$15–$50")]},
        {"h2": "So findest du heraus, was deine Coach-Tasche wert ist",
         "paras": ["Eine realistische Zahl hast du in ein paar Minuten: Bestimm die Tasche und vergleiche sie mit ähnlichen "
                   "Taschen, die tatsächlich verkauft wurden."],
         "bullets": ["Finde das Modell: Lies den Creed-Patch innen in der Tasche. Bei den meisten Taschen ab 1994 sind die "
                     "letzten vier oder mehr Ziffern nach dem Bindestrich die Modellnummer. Such nach „Coach“ und dieser "
                     "Nummer, um den Modellnamen zu finden.",
                     "Prüf das Material: Vollleder ist spürbar mehr wert als beschichtetes Signature-Canvas mit Lederbesatz.",
                     "Schätz den Zustand ehrlich ein: Sieh dir Ecken, Griffkanten, Riemenbefestigungen, Futter, Beschläge und "
                     "Geruch an. Trockenes oder rissiges Leder setzt eine Tasche ans untere Ende ihrer Spanne.",
                     "Notier, was dabei ist: Der originale abnehmbare Riemen, das Hang-Tag und der Staubbeutel helfen alle.",
                     "Vergleiche Verkaufspreise, nicht Angebotspreise: Filtere bei eBay nach verkauften Artikeln. Nimm die "
                     "Mitte dessen, was du findest, nicht den höchsten Ausreißer.",
                     SNAP],
         "table": []},
        {"h2": "Wie alt eine Coach-Tasche ist",
         "paras": ["Der Creed-Patch, das geprägte Lederquadrat innen in den meisten Coach-Taschen, ist der schnellste Weg, "
                   "eine zu datieren. Coach hat nie einen Schlüssel dazu veröffentlicht. Sammler-Ratgeber sind sich über "
                   "die Aufbauten einig, können aber hier und da um ein Jahr abweichen.",
                   "Eine Creed-Nummer allein beweist nicht, dass eine Tasche echt ist: Fälschungen kopieren oft echte "
                   "Nummern, also prüf auch Nähte, Leder und Beschläge."],
         "bullets": ["Made in New York City oder Made in the United States auf dem Creed: ältere Produktion, die meist mehr "
                     "bringt.",
                     "Taschen aus den 1960ern haben oft gar keine Seriennummer; Bonnie Cashin entwarf von 1962 bis 1974 für "
                     "Coach.",
                     "1970er–1980er: Nummern nur aus Ziffern, einmalig für jede Tasche.",
                     "Ab 1994: ein Buchstabe, eine oder zwei Ziffern, ein Buchstabe, ein Bindestrich und vier Ziffern. Der "
                     "erste Buchstabe ist der Monat (A = Januar, ohne I), die Ziffer das Jahr, der zweite Buchstabe die "
                     "Fabrik und die letzten vier Ziffern das Modell. K8P-9870 ist also eine Court Bag (Modell 9870) vom "
                     "Oktober 1998.",
                     "Creeds aus den späten 1990ern und 2000ern nennen andere Länder, Costa Rica, Puerto Rico, Italien und "
                     "dann Asien, weil die Produktion ins Ausland ging.",
                     "2014–2016: Viele Creeds blieben leer, und die Modellnummer stand auf einem kleinen weißen Stoffetikett "
                     "in einer Naht oder Tasche.",
                     "Ein F am Anfang der Modellnummer bedeutet meist, dass die Tasche für Coach Outlet gefertigt wurde; die "
                     "bringen weniger als Linien zum vollen Preis."],
         "table": []},
        {"h2": "Wo du eine Coach-Tasche verkaufst",
         "paras": ["Wo du verkaufst, hängt von der Tasche ab. Vintage-Leder findet bei eBay Sammler; aktuelle Modelle wie die "
                   "Tabby kannst du auf Vinted oder Kleinanzeigen anbieten; teurere Taschen wie die Rogue können sich für "
                   "einen Verkauf in Kommission lohnen."],
         "bullets": ["Vinted: Du zahlst als Verkäufer keine Verkaufsgebühr; den Käuferschutz zahlt der Käufer.",
                     "Kleinanzeigen: viele Käufer in Deutschland, mit Abholung vor Ort oder Versand.",
                     "eBay: die größte Reichweite und der beste Ort, um Verkaufspreise zu recherchieren; stark für "
                     "Vintage-Coach und seltenere Farben.",
                     "Vestiaire Collective und andere Kommissionsplattformen: eine Überlegung wert für teurere Taschen, im "
                     "Tausch gegen eine höhere Gebühr.",
                     "Facebook Marketplace: lokale Barverkäufe ohne Versand, am besten für günstigere Taschen."],
         "table": []}],

    "le-creuset-dutch-oven": [
        {"h2": "Preise für Le-Creuset-Bräter nach Größe",
         "paras": ["Die besten Belege haben wir für den runden 5,5-Quart-Bräter gefunden, die Nummer 26. Bei eBay-Verkäufen "
                   "von Ende September bis Anfang Dezember 2026 lag der mittlere Preis bei etwa $140 für gebrauchte und bei "
                   "etwa $276 für neue Bräter. Der Wert für gebrauchte beruht auf nur 15 Verkäufen.",
                   "Die anderen Zeilen sind Schätzungen aus einem Preisratgeber, der nicht sagt, ob er Verkäufe oder "
                   "Angebotspreise zählt. Sie beschreiben Bräter in ausgezeichnetem Zustand; rechne also mit weniger für "
                   "einen mit Flecken oder Abplatzern. Dieser Ratgeber liegt etwas über unserer Zustandstabelle."],
         "bullets": [],
         "table": [("Größe oder Art", "Typischer Preis"),
                   ("5,5 qt rund (26), gebraucht", "Etwa $140, aus Verkaufspreisen"),
                   ("5,5 qt rund (26), neu", "Etwa $276, aus Verkaufspreisen"),
                   ("3,5 qt rund oder oval, ausgezeichnet", "$110–$190 (Schätzung)"),
                   ("5,5 qt rund, aktuelle Farbe, ausgezeichnet", "$180–$280 (Schätzung)"),
                   ("7,25 qt rund (28), ausgezeichnet", "$200–$320 (Schätzung)"),
                   ("In Frankreich gefertigt, vor 1990", "$120–$400 (Schätzung)")]},
        {"h2": "Was die Zahl auf dem Boden bedeutet",
         "paras": ["Die zweistellige Zahl, die in Topf und Deckel gegossen ist, ist die Größe in Zentimetern, nicht in "
                   "Quart. Sie gibt den Durchmesser eines runden oder die Länge eines ovalen Bräters an, ohne Griffe.",
                   "Manche älteren Töpfe tragen zusätzlich einen Buchstaben. Die Größen hinter den Buchstaben haben sich im "
                   "Lauf der Zeit geändert, ein Deckel mit demselben Buchstaben aus einer anderen Zeit passt also vielleicht "
                   "nicht."],
         "bullets": [],
         "table": [("Zahl auf einem runden Bräter", "Fassungsvermögen"),
                   ("20", "2,75 qt"),
                   ("22", "3,5 qt"),
                   ("24", "4,5 qt"),
                   ("26", "5,5 qt"),
                   ("28", "7,25 qt"),
                   ("30", "9 qt"),
                   ("34", "13,25 qt")]},
        {"h2": "Wie alt ein Le-Creuset-Topf ist",
         "paras": ["Wir haben keinen veröffentlichten Datumscode für diese Töpfe gefunden, also ergibt sich das Alter aus "
                   "mehreren Hinweisen zusammen. Die meisten haben Sammler herausgearbeitet; sie sind deshalb ein Anhaltspunkt "
                   "und kein Beweis."],
         "bullets": ["Boden: Gerippte Böden sind typisch für die 1950er und 1960er. Blankes, flaches Gusseisen deutet auf die "
                     "späten 1960er bis späten 1990er. Ein flacher emaillierter Boden spricht für etwa 2000 oder später.",
                     "Raute: Eine Größenzahl in einer Raute gilt als Zeichen für einen frühen Topf, etwa von 1957 oder davor.",
                     "Deckel: Bügelgriffe kamen vor runden Knäufen.",
                     "Knauf und Griffe: Die Signature-Linie kam 2010 mit größeren Griffen und einem schwarzen Knauf, der bis "
                     "480 °F (etwa 250 °C) hitzebeständig ist. Frühere schwarze Knäufe waren bis 375 °F (etwa 190 °C) "
                     "ausgelegt.",
                     "Design: Die kantige Coquelle von Raymond Loewy kam Ende der 1950er heraus und wurde 2014 neu aufgelegt, "
                     "dann mit flachem emailliertem Boden. Der Mama-Topf von Enzo Mari stammt aus den 1970ern, der Futura von "
                     "1987.",
                     "Prägung: Achte auf Le Creuset und France oder Made in France auf der Unterseite."],
         "table": []},
        {"h2": "Welche Farben und Designs mehr bringen",
         "paras": ["Ausgelaufene Farben sind die, nach denen du suchen solltest. Auf der Liste stehen unter anderem Fennel, "
                   "Fig, Indigo, Persimmon, Kiwi, Dijon und Soleil. Flame, der orangerote Farbton, ist alt, wird aber noch "
                   "hergestellt, die Farbe allein macht einen Topf also nicht selten.",
                   "Ungewöhnliche Designs können weit über die normale Spanne gehen. In einer Reihe von eBay-Verkäufen waren "
                   "eine Enzo-Mari-Cocotte mit Karton für $530, ein Petits-Fruits-Bräter für $400 und ein Bräter zur "
                   "Fußball-WM 1998 in Ballform für $350. Das sind einzelne Verkäufe von Sammlerstücken, die wenig über "
                   "einen schlichten 5,5-Quart-Topf aussagen."],
         "bullets": [],
         "table": []},
        {"h2": "Abplatzer, Flecken und andere Mängel",
         "paras": ["Schau zuerst innen. Ein Abplatzer auf der Kochfläche ist der Mangel, der am meisten zählt, denn die Emaille "
                   "kann weiter ins Essen abblättern. Ein Abplatzer außen ist vor allem optisch, solange das Gusseisen nicht "
                   "gerissen ist."],
         "bullets": ["Abplatzer außen: Ein Preisratgeber setzt so einen Topf bei $40 bis $110 an. Ein anderer schlägt vor, 30 "
                     "bis 50 % abzuziehen.",
                     "Feine Risse in der Emaille innen: etwa 40 bis 60 % des Preises eines makellosen Topfs, nach einer "
                     "Schätzung.",
                     "Fehlender Deckel: Ein Ratgeber zieht $25 bis $40 ab.",
                     "Abgenutzter oder fehlender Knauf: Ein neuer aus Edelstahl kostet bei Le Creuset etwa $24 bis $30, der "
                     "Austausch ist also eine günstige Lösung."],
         "table": []},
        {"h2": "Wo du einen Le-Creuset-Bräter verkaufst",
         "paras": ["Die Töpfe sind schwer, und das bestimmt die Wahl. Ein runder 5,5-Quart-Bräter wird mit etwa 16 lb (gut "
                   "7 kg) angegeben, verpackt mit 18 lb (gut 8 kg). Wieg deinen im Karton, bevor du einen Versandpreis "
                   "nennst."],
         "bullets": ["Kleinanzeigen und Facebook Marketplace: passen für gängige Farben und größere Größen, mit Abholung, ohne "
                     "Porto und ohne Risiko eines Abplatzers beim Versand.",
                     "eBay: die größte Reichweite und die bessere Wahl für ausgelaufene Farben und Sammler-Designs.",
                     "Vinted: Prüf vor dem Inserieren, wie der Versand dort mit einem so schweren Paket umgeht.",
                     "Verpackung: Wickle Deckel und Topf getrennt ein, damit sie nicht aneinanderschlagen können.",
                     "Fotos: Zeig den Boden mit seiner Zahl, das Innere bei Tageslicht, den Rand und jeden Abplatzer aus der "
                     "Nähe."],
         "table": []}],

    "dr-martens-1460-boots": [
        {"h2": "Preise für Dr. Martens 1460 nach Herkunft",
         "paras": ["Das Land auf dem Etikett bewegt den Preis stärker als alles andere. Bei eBay-Verkäufen gebrauchter Paare "
                   "in den USA von September bis Anfang Dezember 2026 lag der mittlere Preis für einen 1460 mit Made in "
                   "England bei etwa $99. Für ein im Ausland gefertigtes Paar oder eins ohne Herkunftsangabe waren es etwa "
                   "$50.",
                   "Die Spannen unten sind die mittlere Hälfte dieser Verkäufe: Ein Viertel der Paare ging für weniger weg, "
                   "ein Viertel für mehr. Vintage gewinnt nicht immer: Viele Paare mit Vintage Made in England im Titel sind "
                   "stark abgenutzt oder sind Schuhe oder Stahlkappenstiefel, und ihr mittlerer Preis lag bei etwa $75. Das "
                   "ist breiter als die Zustandstabelle oben, die ein typisches Paar in jedem Zustand beschreibt."],
         "bullets": [],
         "table": [("Art", "Typischer Gebrauchtpreis (verkauft)"),
                   ("1460, Made in England", "$70–$150"),
                   ("Jedes Modell mit Vintage Made in England im Titel", "$50–$115"),
                   ("1460, im Ausland gefertigt oder Herkunft nicht angegeben", "$34–$75"),
                   ("Jadon Plateau", "$44–$93"),
                   ("2976 Chelsea Boot", "$33–$70"),
                   ("1461 Schuh, im Ausland gefertigt oder Herkunft nicht angegeben", "$42–$75")]},
        {"h2": "Ob deine Docs Made in England sind",
         "paras": ["Schau zuerst auf die Fersenschlaufe, dann aufs Etikett. Bis 2003 fertigte die Marke ihre Stiefel in "
                   "Northamptonshire. Danach ging der größte Teil der Produktion ins Ausland, und eine kleinere "
                   "Premium-Linie lief in der Fabrik in Wollaston weiter.",
                   "Made in England heißt also nicht alt. Dieselbe Fabrik verkauft heute noch einen neuen 1460 Vintage für "
                   "$280, und dieses Modell ist ein aktueller Stiefel im älteren Stil."],
         "bullets": ["Fersenschlaufe: Paare aus der Premium-Linie tragen Made in England auf der Schlaufe. Beim aktuellen 1460 "
                     "Vintage ist die Schlaufe in goldener Schreibschrift beschriftet.",
                     "Herkunftsetikett: Standardpaare werden heute vor allem in China, Vietnam, Laos und Thailand gefertigt.",
                     "Leder: Der aktuelle 1460 Vintage aus England verwendet Quilon, das eine hellbraune Grundierung hat, die "
                     "dort durchscheint, wo die Oberfläche abgenutzt ist. Ein Tester stellte fest, dass verkratzte Paare aus "
                     "Thailand schwarz blieben.",
                     "Alter: Etikettdesigns und Sohlenprägungen haben sich über die Jahre geändert, aber wir haben keinen "
                     "veröffentlichten Schlüssel gefunden, der ein Paar aufs Jahr datiert. Ein englisches Etikett ohne "
                     "weiteren Hinweis sagt dir nur, dass die Stiefel von vor 2003 sein könnten."],
         "table": []},
        {"h2": "Welches Leder du hast und wie es sich trägt",
         "paras": ["Nenn das Leder im Inserat, denn Käufer suchen danach. Verlässliche Verkaufspreise nach Leder haben wir "
                   "nicht gefunden, deshalb stehen hier keine Dollarbeträge."],
         "bullets": [],
         "table": [("Leder", "Woran du es erkennst"),
                   ("Smooth", "Gleichmäßige, geschliffene Oberfläche; steif, bis es eingetragen ist"),
                   ("Nappa", "Weich, schwer und glatt; behält seine Form"),
                   ("Virginia", "Weich und feinnarbig mit leichter Körnung"),
                   ("Crazy Horse", "Gewachst und im Used-Look; die Farbe verändert sich beim Reiben"),
                   ("Quilon", "Schwarz oder Oxblood über hellbrauner Grundierung; strukturiert und steif"),
                   ("Patent Lamper", "Glänzendes beschichtetes Leder"),
                   ("Felix Rub Off", "Mattes Kunstmaterial, kein Leder")]},
        {"h2": "Was du vor dem Bepreisen prüfen solltest",
         "paras": ["Gute Sohlen zählen mehr als Schrammen, denn die Sohle ist das, was sich schwer reparieren lässt. Sie ist "
                   "mit einem Kunststoffrahmen verschweißt, ein Schuster muss sie also herausschneiden, und nicht jede "
                   "Werkstatt übernimmt das. Die Rechnung kann fast so hoch ausfallen wie der Preis eines neuen Paars.",
                   "Ein durchgelaufenes Paar verkaufst du deshalb meist am besten so, wie es ist, am unteren Ende, mit "
                   "gezeigter Abnutzung."],
         "bullets": ["Profil: Fotografiere beide Sohlen und Absätze. Abgelaufenes Profil senkt die Einstufung.",
                     "Obermaterial: Achte auf tiefe Knicke und Schrammen. Risse und Abblättern können auch auf eine Fälschung "
                     "aus Lederfaserstoff hindeuten.",
                     "Nähte: Sie sollten gleichmäßig sein und durch den Rand der Sohle gehen. Gelb ist die typische Farbe, "
                     "aber echte Paare gibt es auch mit schwarzem oder weißem Garn.",
                     "Schreibweise: Ein Etikett oder eine Sohle mit falsch geschriebenem Namen ist ein Warnzeichen.",
                     "Plateaus: Eine beschädigte Jadon-Sohle ist teuer oder gar nicht zu reparieren."],
         "table": []},
        {"h2": "Wo du Dr. Martens Stiefel verkaufst",
         "paras": ["Bei den meisten Paaren geht es um Reichweite gegen Gebühren."],
         "bullets": ["Vinted: Du zahlst als Verkäufer keine Verkaufsgebühr; den Käuferschutz zahlt der Käufer.",
                     "Kleinanzeigen: viele Käufer in Deutschland, mit Abholung vor Ort, also ohne Versand der schweren "
                     "Stiefel.",
                     "eBay: der einfachste Ort, um Verkaufspreise zu prüfen, und passend für Made-in-England-Paare, nach "
                     "denen ein Sammler vielleicht sucht.",
                     "Depop: einen Versuch wert für aktuelle Modelle und Plateaus.",
                     "Grailed: eine Option für Herrengrößen und Paare aus England.",
                     "Vestiaire Collective: Wir haben einen 1460 für Herren in sehr gutem Zustand gesehen, der für etwa $84 "
                     "als verkauft markiert war. Das ist ein einzelner Verkauf, also nimm ihn nicht als üblichen Preis.",
                     "Größe: Gib die UK-Größe aus dem Stiefel an, dazu die EU-Größe, und ob es um Herren- oder Damengrößen "
                     "geht.",
                     "Versand: Wieg die Stiefel im Karton, bevor du entscheidest, wer das Porto zahlt, denn Lederstiefel "
                     "sind nicht leicht."],
         "table": []}],

    "kitchenaid-stand-mixer": [
        {"h2": "KitchenAid-Modelle und was sie gebraucht bringen",
         "paras": ["Das Modell zählt mehr als die Farbe. Eine Classic mit 4,5 Quart liegt am unteren Ende der Spanne, die "
                   "Artisan mit 5 Quart in der Mitte und die Professional-Modelle mit Schüsselheber darüber.",
                   "Die Zahlen unten sind Schätzungen. Sie stammen aus Wiederverkaufsratgebern von 2026, nicht aus "
                   "ausgezählten abgeschlossenen Verkäufen, und die Ratgeber sind sich nicht einig: Einer setzt eine "
                   "typische gebrauchte 5-Quart-Maschine bei etwa $130 an, andere eine saubere Artisan bei $150 oder mehr. "
                   "Gleich sie mit aktuellen verkauften Angeboten für dein genaues Modell ab."],
         "bullets": [],
         "table": [("Modell", "Typischer Gebrauchtpreis (Schätzung)"),
                   ("Classic, 4,5 qt, mit Kippkopf", "$100–$180"),
                   ("Artisan, 5 qt, mit Kippkopf", "$150–$280"),
                   ("Professional 5 Plus / Professional 600, mit Schüsselheber", "$200–$350"),
                   ("Commercial oder 8 qt", "Ab $350"),
                   ("Aus der Hobart-Zeit, K5-A oder K45 (vor 1986)", "$150–$400, je nach Zustand"),
                   ("Defekt, für Ersatzteile", "$20–$80")]},
        {"h2": "Welche KitchenAid du hast",
         "paras": ["Fang damit an, wie die Schüssel befestigt ist. Bei einer Maschine mit Kippkopf klappt der Kopf nach hinten. "
                   "Bei einer Maschine mit Schüsselheber ist der Kopf fest, und die Schüssel wird zu ihm hochgefahren. Dann "
                   "lies die Modellnummer.",
                   "Stell den Geschwindigkeitsregler auf 0, zieh den Stecker und leg die Maschine auf ein gefaltetes "
                   "Handtuch. Modell- und Seriennummer stehen auf einem Aufkleber unter dem Sockel."],
         "bullets": ["Classic: 4,5 Quart, Kippkopf, etwa 22 lb.",
                     "Artisan: 5 Quart, Kippkopf, etwa 23 lb.",
                     "Professional 5 Plus: 5 Quart, Schüsselheber, etwa 30 lb.",
                     "Professional 600: 6 Quart, Schüsselheber, etwa 28 lb.",
                     "Artisan Mini: 3,5 Quart, Kippkopf, etwa 16,5 lb."],
         "table": []},
        {"h2": "Wie alt eine KitchenAid ist",
         "paras": ["Das entscheidende Jahr ist 1986, als Whirlpool die Marke von Hobart übernahm. KitchenAid selbst nennt "
                   "Maschinen aus der Hobart-Zeit vor 1986 Vintage.",
                   "Die Formate der Seriennummern haben sich über die Jahre geändert, sieh deine eigene Entschlüsselung also "
                   "als Schätzung. Für ein sicheres Datum bittet KitchenAid, den Kundenservice mit Modell- und Seriennummer "
                   "zu kontaktieren."],
         "bullets": ["Achte auf den Namen Hobart auf dem Metallzierband um den Kopf. Das hilft, wenn der Aufkleber abgerieben "
                     "ist.",
                     "Bei bestimmten Hobart-Maschinen sind die ersten drei Ziffern der Seriennummer der Tag im Jahr und die "
                     "letzten zwei das Jahr. Eine Nummer wie 10085 hieße also 10. April 1985.",
                     "Seriennummern aus der Whirlpool-Zeit sind neun Zeichen lang und beginnen mit W.",
                     "Die Farbe grenzt das Datum nur ein. Harvest Wheat und Avocado kamen 1970, aber eine Farbe konnte "
                     "jahrelang im Handel bleiben.",
                     "Die K-45 stammt von 1969 und die K5A mit Schüsselheber von 1941. Der Modellname allein verrät dir also "
                     "das früheste mögliche Datum, nicht das Baujahr deiner Maschine."],
         "table": []},
        {"h2": "Was du prüfen solltest und was Reparaturen kosten",
         "paras": ["Lass die Maschine mit aufgesetzter Schüssel alle zehn Stufen durchlaufen und hör auf Mahlen oder Jaulen. "
                   "Film den Test und füg das Video oder einen Ausschnitt deinem Inserat hinzu, wenn die Plattform das "
                   "erlaubt.",
                   "Öl an der Rührwelle sieht oft schlimmer aus, als es ist. Es kann einfach altes Fett sein, das sich beim "
                   "Lagern getrennt hat. Mahlgeräusche, ausgeleierte Zahnräder oder ein Motor, der nicht anläuft, sind "
                   "ernster."],
         "bullets": ["Schneckenrad: Das Teil kostet etwa $19, und ein geschickter Bastler braucht 30 bis 60 Minuten oder mehr. "
                     "Ist es abgenutzt, blockiert die Maschine oder dreht sich nicht.",
                     "Neu fetten: etwa $15 bis $55 für Material, wenn du es selbst machst. Ein Spezialbetrieb in den USA "
                     "verlangt ab $125 plus Versand.",
                     "Kompletter Neuaufbau beim selben Betrieb: $380 für eine Maschine mit Kippkopf, $400 für eine mit "
                     "Schüsselheber und $500 für eine von 1978 oder früher.",
                     "Reparatur von Getriebe oder Zahnrädern in einer Werkstatt: grob $130 bis $325, laut einem "
                     "US-Kostenratgeber.",
                     "Zubehörantrieb: Wackel daran. Zu viel Spiel ist ein Zeichen von Verschleiß.",
                     "Ein kompletter Neuaufbau kann mehr kosten, als eine gebrauchte Artisan bringt; nur für den Verkauf "
                     "lohnt er sich also selten."],
         "table": []},
        {"h2": "Wo du eine KitchenAid verkaufst",
         "paras": ["Hier entscheidet das Gewicht. Haushaltsmodelle wiegen etwa 22 bis 32 lb (rund 10 bis 14,5 kg), bevor die "
                   "Schüssel eingepackt ist, ein Barverkauf vor Ort ist also meist der einfachste Weg."],
         "bullets": ["Kleinanzeigen und Facebook Marketplace: kein Karton und kein Porto, und der Käufer kann die Maschine "
                     "laufen sehen.",
                     "eBay: das Verpacken wert bei einer Maschine aus der Hobart-Zeit oder einer ungewöhnlichen Farbe, wo der "
                     "richtige Käufer weit weg sein kann. Nimm zwei stabile Kartons und hol dir mit echtem Gewicht und "
                     "Kartongröße ein Versandangebot, bevor du den Preis festlegst.",
                     "Extra-Zubehör: Überleg, es einzeln zu inserieren. Ratgeber setzen ein gebrauchtes Nudelwalzen-Set bei "
                     "$50 bis $100 an und einen Fleischwolf oder Spiralschneider bei $20 bis $40.",
                     "Passform: Laut KitchenAid passen Aufsätze für den Zubehörantrieb an alle seine Küchenmaschinen, egal "
                     "wie alt. Die Schüsseln unterscheiden sich zwischen den Modellen, also gib an, zu welchem Modell deine "
                     "Schüssel gehört."],
         "table": []}],
}

FAQS = {
    "lululemon-align-leggings": [
        ("Verkaufen sich gebrauchte Lululemon Align Leggings gut?",
         "Ja. In den USA gehören sie zu den meistgehandelten Sportteilen auf Second-Hand-Plattformen. Paare in "
         "Standardfarben ohne Knötchen verkaufen sich am schnellsten; fotografiere Größenpunkt, Rip-Tag und Po, damit "
         "Käufer sie beurteilen können."),
        ("Bilden Align-Leggings Knötchen?",
         "Das kann passieren. Nulu ist ein weicher, angerauter Stoff und bildet dort Knötchen, wo er reibt, vor allem an "
         "den Innenseiten der Oberschenkel und am Po. Leichte Knötchen bedeuten in der Tabelle die Zeile Gut; starke "
         "Knötchen oder dünner Stoff die Zeile Getragen."),
    ],
    "levis-501-vintage": [
        ("Heißt ein rotes Tab mit Big E, dass meine Levi's alt sind?",
         "Bei einem Originalpaar ja: Levi's hat das Tab 1971 auf ein kleines e umgestellt. Aber auch Neuauflagen von "
         "Levi's Vintage Clothing tragen Big-E-Tabs, also prüf die Pflegeetiketten und die anderen Details, bevor du ein "
         "Paar Vintage nennst."),
        ("Wie finde ich heraus, was meine Vintage-Levi's wert sind?",
         "Datier das Paar anhand von Tab, Selvedge und Etiketten, miss Bundweite und Innenbeinlänge flach liegend und "
         "vergleiche verkaufte eBay-Angebote für Paare aus derselben Epoche in derselben Größe."),
    ],
    "air-jordan-1": [
        ("Verkauft sich ein Jordan 1 Mid so gut wie ein High?",
         "Nein. Mids werden in größeren Stückzahlen und in einer anderen Form als das Original gebaut, deshalb bringen sie "
         "meist deutlich weniger als Retro High OG in einem ähnlichen Colorway."),
        ("Wo steht der Style-Code bei Air Jordan 1?",
         "Auf dem Größenetikett innen an der Zunge und auf dem Etikett am Karton. Er bestimmt den genauen Release, und "
         "nach dem richtet sich der Preis."),
    ],
    "nike-dunk-low": [
        ("Was ist der Unterschied zwischen einem Nike SB Dunk und einem normalen Dunk Low?",
         "SB Dunks kommen von Nikes Skateboard-Linie, die seit 2002 Dunks baut. Sie haben eine dicke, gepolsterte Zunge "
         "und Nike-SB-Branding, und viele waren limitierte Releases, die deutlich mehr bringen als General Releases."),
        ("Fallen Dunks für Damen anders aus als für Herren?",
         "Ja. In US-Größen liegen Nikes Damengrößen 1,5 über den Herrengrößen, eine US-Damen-8,5 ist also eine "
         "US-Herren-7. Gib im Inserat an, welche Größenangabe dein Paar hat."),
    ],
    "adidas-samba": [
        ("Warum wird die Gummisohle meiner Sambas gelb?",
         "Naturgummi dunkelt nach und vergilbt, wenn er oxidiert, durch Tragen und durch Zeit und Licht, deshalb ändern "
         "auch ungetragene Paare ihre Farbe. Zeig die Sohle auf deinen Fotos deutlich."),
        ("Was ist der Unterschied zwischen dem Samba OG und dem Samba ADV?",
         "Der Samba OG ist der klassische Schuh mit T-Kappe aus Wildleder und Gummisohle. Der Samba ADV ist die Version "
         "von Adidas Skateboarding, gebaut zum Skaten. Sie haben unterschiedliche Style-Codes und bringen unterschiedliche "
         "Preise."),
    ],
    "north-face-nuptse-700": [
        ("Kann ich eine Nuptse vor dem Verkauf waschen?",
         "Meist ja. Halte dich an das Pflegeetikett, nimm ein Waschmittel für Daunen und trockne sie bei niedriger "
         "Temperatur mit Trocknerbällen, damit sich Klumpen lösen. Eine saubere Jacke mit voller Bauschkraft sieht auf "
         "Fotos besser aus und verkauft sich besser."),
        ("Wo steht die Style-Nummer bei einer North Face Jacke?",
         "Auf dem Pflegeetikett innen in der Jacke. Style-Nummern von The North Face beginnen mit NF0A; such danach, um "
         "Modell und Farbe zu bestätigen."),
    ],
    "maison-margiela-replica-sneakers": [
        ("Was bedeuten die vier Stiche an Margiela Replicas?",
         "Sie sind das Erkennungszeichen des Hauses. Die Etiketten von Maison Margiela sind mit vier weißen Stichen "
         "angenäht, und beim Replica-Sneaker sind die vier Stiche hinten an der Ferse zu sehen."),
        ("Was bedeutet die Zahl 22 auf Margiela-Schuhen?",
         "Margielas Etikett listet die Zahlen 0 bis 23, und die eingekreiste sagt, zu welcher Linie ein Stück gehört. "
         "22 steht für Schuhe."),
    ],
    "stone-island-hoodie": [
        ("Kann ich einen Stone Island Echtheitscode prüfen?",
         "Bei neueren Stücken ja. Sie haben innen ein Etikett mit einem Certilogo-Code, der sich auf der Website von "
         "Certilogo prüfen lässt. Ältere Stücke haben vielleicht keinen, dann achten Käufer stattdessen auf Badge und "
         "Etiketten."),
        ("Warum sieht mein Stone Island Hoodie verblasst aus?",
         "Viele Stone-Island-Sweatshirts sind stückgefärbt, und die Farbe verblasst durch Waschen und Sonnenlicht. Leichtes "
         "Ausbleichen bedeutet in der Tabelle die Zeile Gut; starkes Ausbleichen die Zeile Getragen."),
    ],
    # Coach, Le Creuset, Dr. Martens and KitchenAid: the English carries its extra
    # questions inside ITEMS' `faqs`, not as a separate list, so none here.
    "coach-leather-handbag": [],
    "le-creuset-dutch-oven": [],
    "dr-martens-1460-boots": [],
    "kitchenaid-stand-mixer": [],
}
