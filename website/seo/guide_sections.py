"""Long-form sections for the English /worth guides, in the shape of ITEMS' `sections`.

Coach, Dr. Martens, KitchenAid and Le Creuset carry theirs inline in ITEMS.
These ten were the next in line (December 2026): the guides with their own
SEARCH_TITLES, the ones the homepage's demo and Real finds link to, and the
sneakers. Each was a ~350-word page from the one template, which is what
Google's scaled-content policy describes, and the searches that reach them ask
how to tell what you have and what lowers the price, which a range cannot
answer. The Maison Margiela Replica and Stone Island hoodie guides (also
December 2026) were written with theirs from the start; their prices are
SnapWorth's estimates, with no PRICE_BASIS entry. The other 22 followed on
2026-12-28, one file per kind of item (guide_sections_bags, _outer, _wear and
_home), merged in at the bottom of this one; after them every English guide
has long-form sections.

`FAQS[slug]` are questions added after the item's own `faqs`, on the page and
in its FAQPage schema alike (check_faq_visible.py holds the two together).

`SECTIONS[slug]` is a list of sections, each an h2 with paragraphs, then an
optional list, then an optional table whose first row is its header, rendered
by build_seo.sections_html. `PRICE_NOTES[slug]` is the guide-specific half of
its "How these prices were set" section; the other half is the PRICE_BASIS
sentence the disclaimer already carries, or, for a guide whose prices nobody
has checked against a source, TEXT["basis_unchecked"].

English only: build_worth_i18n reads none of this, and the translated guides
stay as they are. Only well-known, checkable facts are here; anything a
reference could not confirm was left out rather than hedged in.
"""

SECTIONS = {
    "lululemon-align-leggings": [
        {"h2": "How to tell which Align leggings you have",
         "paras": ["Buyers search by style, inseam and color, so find all three before you list. Most of it is on the "
                   "tags inside the waistband and the side seam.",
                   "Align leggings are made from Nulu, Lululemon's soft, brushed fabric. If a pair feels slick or "
                   "compressive rather than buttery, it is probably a different style, such as Wunder Under or Wunder "
                   "Train, and should be listed under that name."],
         "bullets": ["Size dot: a small round label inside the waistband shows the size. It is easy to cut out by "
                     "mistake, and buyers notice when it is missing.",
                     "Rip tag: the long, multi-page care label in the side seam carries the style number, fabric "
                     "content and care instructions. Women's style numbers begin with LW. Search the number to find "
                     "the style name and season.",
                     "Inseam: measure from the crotch seam to the hem. Align pants are commonly sold in 25-inch and "
                     "28-inch lengths, with shorter crops and longer tall lengths too; give the measured inseam, not "
                     "only the tag's.",
                     "Waistband pocket: Align pants have a small hidden pocket inside the waistband for a card or key.",
                     "Color: Lululemon names its colors, and a few limited or discontinued shades are what push a pair "
                     "above the usual range. Put the color name in your title if you can find it."],
         "table": []},
        {"h2": "What lowers the price of used Aligns",
         "paras": ["Nulu is soft because it is brushed, and that is also why it pills. Wear shows first where the "
                   "fabric rubs, so check those places in daylight before you grade a pair."],
         "bullets": ["Pilling on the inner thighs, seat and waistband: the most common fault, and the first thing "
                     "buyers ask about.",
                     "Thinning or sheerness: stretch the seat over your hand or do a squat test in front of a light. A "
                     "pair that has gone see-through sells at the bottom of the range, if at all.",
                     "Waistband rolling or loose elastic.",
                     "Fading, stains and snags from velcro or jewelry.",
                     "A missing size dot or a cut rip tag: the pair is harder to identify and harder to trust, so it "
                     "sells for less.",
                     "Pet hair and lint: Nulu attracts both. Lint-roll the pair before you photograph it."],
         "table": []},
        {"h2": "How to work out what your Aligns are worth",
         "paras": ["Most used Aligns sell for a fraction of their retail price, so start from what pairs like yours "
                   "have actually sold for."],
         "bullets": ["Identify the pair: style name, inseam, size and color, from the tags.",
                     "Grade it honestly: like new means no pilling and full opacity; worn means visible pilling or "
                     "thinning.",
                     "Compare sold prices, not asking prices: filter Poshmark and eBay to sold listings for the same "
                     "style and inseam.",
                     "Photograph the size dot, the rip tag, the seat and the inner thighs. Clear tag shots answer the "
                     "authenticity question before a buyer asks it.",
                     "Lululemon also runs its own resale program, Like New, in the US. It takes eligible items back "
                     "in stores for store credit, which is worth comparing with a cash sale."],
         "table": []}],

    "ray-ban-wayfarer-sunglasses": [
        {"h2": "How to tell which Wayfarer you have",
         "paras": ["Ray-Ban prints the model, color and size on the inside of the arms. Read them before you list: they "
                   "tell a buyer exactly which pair this is, and a pair with nothing printed there is a warning sign.",
                   "A typical marking reads RB2140 901 50□22. RB2140 is the model, 901 the color code (901 is black), "
                   "50 the lens width in millimeters and 22 the bridge."],
         "bullets": [],
         "table": [("Model number", "Which Wayfarer"),
                   ("RB2140", "Original Wayfarer: the classic, more tilted frame"),
                   ("RB2132", "New Wayfarer: smaller, with less tilt"),
                   ("RB4105", "Folding Wayfarer: folds at the bridge and hinges")]},
        {"h2": "How to check a pair is genuine",
         "paras": ["Wayfarers are among the most copied sunglasses there are, so buyers look closely. None of these "
                   "checks is proof on its own, but a genuine pair passes all of them."],
         "bullets": ["RB etching: a tiny RB is etched into the left lens near the hinge. It is faint, so hold the "
                     "lens to the light to find it.",
                     "Lens logo: the Ray-Ban logo sits in the top corner of the right lens. A small P beside it means "
                     "the lenses are polarized.",
                     "Arm markings: model, color code and size inside the arms, with the country of manufacture. "
                     "Current pairs are mostly made in Italy, and some lines are made in China.",
                     "Hinges: genuine frames have solid metal hinges set into the acetate, and the arms open and close "
                     "smoothly.",
                     "Lenses: the classic Wayfarer lens is G-15, a grey-green glass tint. Lightweight, plasticky lenses "
                     "on a pair sold as G-15 are worth a second look."],
         "table": []},
        {"h2": "Vintage Bausch & Lomb Ray-Bans",
         "paras": ["Ray-Ban belonged to Bausch & Lomb until 1999, when it was sold to Luxottica. Pairs from the B&L "
                   "years were made in the USA, and collectors pay more for them than for current pairs in the same "
                   "condition.",
                   "Look for B&L Ray-Ban USA on the frame and a small BL etched into the lens in place of the RB. Say so "
                   "in your title, because that is what collectors search for."],
         "bullets": [],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Lenses decide most of it. A buyer can replace a scratched lens, but they price the pair as though "
                   "they will have to."],
         "bullets": ["Scratched or coated lenses, especially in the middle of the lens where you look through it.",
                     "Prescription lenses fitted in place of the originals: the pair loses its G-15 lenses, and most "
                     "buyers want those.",
                     "Loose, bent or broken hinges, and arms that no longer close evenly.",
                     "Cracked or faded acetate, and worn temple tips.",
                     "A missing case and cloth: not a big drop, but complete pairs sell faster.",
                     "Markings worn away inside the arms, which makes the pair hard to identify."],
         "table": []}],

    "nike-air-max-90": [
        {"h2": "How to identify your Air Max 90s",
         "paras": ["The Air Max 90 was designed by Tinker Hatfield and came out in 1990 as the Air Max III; the name it "
                   "goes by now came later. The original colorway, now called Infrared, is white, grey and black with "
                   "a bright red accent, and Nike has reissued it several times.",
                   "Before you list, find the style code. It is what buyers search and what sold listings are filed "
                   "under."],
         "bullets": ["Size tag: inside the tongue. It shows the size in several systems, the country of manufacture, a "
                     "production date range and the style code.",
                     "Style code: six characters, a dash and three digits. The first six identify the release and "
                     "the last three digits are the color code.",
                     "Box label: on a pair with its box, the style code and size on the label should match the size "
                     "tag. A mismatch makes buyers suspicious.",
                     "Collaboration and limited pairs: their style codes and tongue or insole branding differ from "
                     "general releases. Name the collaboration in your title if there is one.",
                     "Women's and kids' pairs: give the size the tag shows, and say whether it is a men's, women's or "
                     "grade-school size."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Air Max 90s are built around a visible air unit in the heel and a polyurethane midsole. Both age, "
                   "and both are what buyers check first."],
         "bullets": ["A popped or flat air unit: the most serious fault, and not one a seller can fix.",
                     "Crumbling or cracked midsole: polyurethane breaks down with age even on unworn pairs, so an old "
                     "deadstock pair can be unwearable. Flex the midsole gently and look for cracks before you call a "
                     "pair deadstock.",
                     "Yellowing on the midsole, the air window and white leather.",
                     "Sole separation, heel drag and worn tread.",
                     "Creasing across the toe box and scuffed or peeling mudguards.",
                     "No box, or a box whose label does not match: worth less to buyers who resell or collect."],
         "table": []},
        {"h2": "How to work out what your pair is worth",
         "paras": ["General-release Air Max 90s are plentiful, so the price comes down to the colorway, the condition "
                   "and the size."],
         "bullets": ["Find the style code on the size tag and search it with the word sold, or look it up on StockX "
                     "or GOAT for recent sales of deadstock pairs.",
                     "Treat a worn pair differently: marketplace averages describe new pairs, so compare a worn pair "
                     "with sold eBay listings for worn ones.",
                     "Grade it honestly: look at the toe box, the heel, the air unit and the soles in daylight.",
                     "Clean the pair before you photograph it, and show both sides, the soles, the size tag and the box.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []}],

    "levis-501-vintage": [
        {"h2": "How to tell how old your Levi's 501s are",
         "paras": ["A few details on the tab, the seams, the button and the tags date a pair of 501s to an era, and "
                   "era is what vintage buyers pay for. Read them together: any one of them can mislead on its own.",
                   "Levi's also makes reissues of old 501s under its Levi's Vintage Clothing line. They copy the old "
                   "details closely and sell well, but they are not original vintage, so check the tags before you "
                   "call a pair vintage."],
         "bullets": ["Red tab: a tab reading LEVI'S in capitals, the big E, means a pair made before 1971. After that "
                     "the tab reads Levi's, with a small e.",
                     "Selvedge: turn the jeans inside out and look at the outseam. A clean finished edge with a red line "
                     "is redline selvedge, used on 501s until the early 1980s.",
                     "Back patch: leather patches gave way to paper or card patches in the 1950s, so a leather patch "
                     "on an original pair points to an early one.",
                     "Top button: a number is stamped on the back of the top button. It identifies the factory, and "
                     "collectors use it to tell where a pair was made.",
                     "Care tags: pairs from the 1970s on have care tags sewn inside. Most pairs whose tag says Made "
                     "in USA are from before 2003, when Levi's closed its last American factories; a few later premium "
                     "lines were made in the US too, so read the other clues as well.",
                     "Red tab color: 501s carry the red tab. An orange tab belongs to a different Levi's line."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Vintage denim is forgiving. Fading, honest wear and old repairs are part of what buyers want; "
                   "damage that stops a pair being worn is not."],
         "bullets": ["Crotch blowouts and holes in the seat: the most common serious fault on worn 501s.",
                     "Altered pairs: a taken-in waist or a cut hem changes the measurements buyers filter by. Say so "
                     "in the listing.",
                     "Stains, paint and bleach spots, unless they are part of a look buyers want.",
                     "Missing or faded tags: the pair is harder to date and so harder to price as vintage.",
                     "Stretched or broken belt loops and button holes.",
                     "Wrong measurements: vintage 501s often measure smaller than the tag size after years of washing. "
                     "List the measured waist and inseam, laid flat."],
         "table": []},
        {"h2": "How to work out what your 501s are worth",
         "paras": ["Start with the era, then the condition, then the size. A made-in-USA pair in a common size and "
                   "good condition sits in the vintage row of the table above; a big E or selvedge pair can go well "
                   "past it."],
         "bullets": ["Date the pair from the tab, selvedge, patch and tags above.",
                     "Measure the waist across the top laid flat and double it, then the inseam from the crotch seam "
                     "to the hem.",
                     "Compare sold listings on eBay, filtered to sold items, for the same era and measurements.",
                     "Photograph the tab, the back patch, the button back, the care tag and any selvedge, close up.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []}],

    "air-jordan-1": [
        {"h2": "High, Mid or Low: which Air Jordan 1 you have",
         "paras": ["The Air Jordan 1 came out in 1985, designed by Peter Moore for Michael Jordan's first signature "
                   "shoe. The Chicago, Bred and Royal colorways date from that first run, and reissues of them are "
                   "among the most sought-after pairs.",
                   "The version moves the price more than anything but the colorway. Retro High OG pairs, made in the "
                   "original high-top shape, sell for the most; Mids sell for much less."],
         "bullets": ["Retro High OG: a Nike Air label on the tongue and the Wings logo on the collar. Many carry style "
                     "codes beginning 555088.",
                     "Mid: a lower collar and a Jumpman logo on the tongue. Many carry style codes beginning 554724.",
                     "Low: a low-cut shoe, sold in large numbers in general-release colorways.",
                     "Size tag: inside the tongue, with the style code, size, country of manufacture and a production "
                     "date range. The style code should match the box label.",
                     "Name the colorway as buyers know it, such as Chicago, Bred or Royal, and the year of the release "
                     "if you know it."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Jordan 1s are leather shoes with a cupsole, and wear shows in predictable places. Grade them in "
                   "daylight and photograph each of these."],
         "bullets": ["Creasing across the toe box: almost every worn pair has some, and deep creasing pushes a pair "
                     "toward the worn row.",
                     "Heel drag and worn outsoles.",
                     "Yellowed midsoles and cracked midsole paint.",
                     "Scuffs, stains and cracked leather, especially on older pairs.",
                     "A missing or damaged box, or a box whose label does not match the shoes.",
                     "Replaced laces or insoles: keep the originals with the pair if you have them."],
         "table": []},
        {"h2": "How to work out what your Jordan 1s are worth",
         "paras": ["Two pairs that look alike can be hundreds of dollars apart, so price from the exact release and "
                   "not from the model name."],
         "bullets": ["Find the style code on the size tag and search it. It tells you the exact release, which is what "
                     "the price follows.",
                     "Check recent sales for that code on StockX or GOAT for deadstock pairs.",
                     "For a worn pair, compare sold eBay listings for worn pairs of the same release; marketplace "
                     "averages describe new pairs.",
                     "Photograph both sides, the heel, the soles, the size tag, the Wings logo and the box label.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []}],

    "nike-dunk-low": [
        {"h2": "How to identify your Dunk Lows",
         "paras": ["The Dunk came out in 1985 as a college basketball shoe, designed by Peter Moore, in colorways "
                   "matched to university teams. Nike SB, its skateboarding line, began making Dunks in 2002, and SB "
                   "pairs are built differently from general releases.",
                   "The style code on the size tag tells you which pair you have. The black-and-white Panda, for "
                   "example, is DD1391-100 in men's sizes."],
         "bullets": ["Size tag: inside the tongue, with the style code, size, country of manufacture and a production "
                     "date range. It should match the box label.",
                     "Nike SB Dunk: a thick, padded tongue and Nike SB branding on the tongue tag. Many SB releases "
                     "were made in limited numbers.",
                     "Women's pairs: women's sizes run 1.5 above men's, so a women's 8.5 is a men's 7. Say which you "
                     "have, because buyers filter by it.",
                     "Kids' pairs: grade-school sizes have their own style codes and sell for less than adult pairs.",
                     "Colorway: name it as buyers know it, such as Panda, and say whether it is a general release or a "
                     "limited one."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Most Dunk Lows on resale sites are general releases, so condition separates one pair from the "
                   "next."],
         "bullets": ["Toe-box creasing: the fault buyers look at first.",
                     "Heel drag and worn outsoles.",
                     "Scuffs and stains on the leather, and yellowing on white soles.",
                     "Fraying on the Swoosh or heel stitching.",
                     "A missing box, or a box label that does not match the size tag.",
                     "Dirty insoles and odor: replace nothing, but clean what you can before you photograph the pair."],
         "table": []},
        {"h2": "How to work out what your Dunks are worth",
         "paras": ["Panda and other heavily restocked colorways now trade below retail, while SB and limited pairs can "
                   "sell far above the ranges here. Find out which group yours is in first."],
         "bullets": ["Search the style code from the size tag. It separates a general release from a limited or SB "
                     "pair that looks similar.",
                     "Check recent StockX or GOAT sales for deadstock pairs of that code.",
                     "For a worn pair, compare sold eBay listings for worn pairs; new-pair averages are too high.",
                     "Photograph both sides, the toe box, the heel, the soles, the size tag and the box label.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []}],

    "adidas-samba": [
        {"h2": "How to tell which Samba you have",
         "paras": ["The Samba dates from around 1950, when Adidas made it as a football trainer for hard and frozen "
                   "ground. It became a terrace and street shoe, and the Samba OG, with a suede T-shaped toe overlay "
                   "and a gum sole, is the version most people now want.",
                   "Several shoes carry the Samba name, and they do not sell for the same. Check the style code on the "
                   "tongue label before you list."],
         "bullets": ["Samba OG: leather upper, suede T-toe, gum sole and Samba in gold lettering on the side. The "
                     "classic white pair is B75806 and the classic black one B75807.",
                     "Samba ADV: Adidas Skateboarding's version, built for skating.",
                     "Samba XLG, Decon and other versions: newer takes with their own style codes. Name the version in "
                     "your title, because buyers search for it.",
                     "Collaborations: pairs made with designers such as Wales Bonner carry their own branding and sell "
                     "above the ranges here.",
                     "Tongue label: shows the style code, size and country of manufacture. It should match the box "
                     "label."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["The parts that make a Samba look like a Samba are the parts that wear: the suede toe, the gum sole "
                   "and the stripes."],
         "bullets": ["Gum sole darkening or yellowing: natural gum oxidizes with time and light, so even unworn pairs "
                     "change color.",
                     "Scuffed or flattened suede on the T-toe.",
                     "Creasing across the leather toe and heel wear.",
                     "Lifting or peeling stripes and loose stitching.",
                     "Worn heel tread, which shows quickly on the thin sole.",
                     "No box, or a box whose label does not match the tongue label."],
         "table": []},
        {"h2": "How to work out what your Sambas are worth",
         "paras": ["The classic black and white OGs are made in large numbers, so the price follows condition closely. "
                   "Limited colors and collaborations follow demand instead."],
         "bullets": ["Find the style code on the tongue label and search it.",
                     "Check recent StockX sales for deadstock pairs of that code.",
                     "For a worn pair, compare sold listings on Depop and eBay for worn pairs.",
                     "Brush the suede and wipe the leather and sole before you photograph them, and show the toe, the "
                     "sole and the tongue label up close.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []}],

    "new-balance-550": [
        {"h2": "How to identify your New Balance 550s",
         "paras": ["New Balance first made the 550 as a basketball shoe in 1989. It was brought back in 2020, starting "
                   "with a collaboration with Aimé Leon Dore, and has been one of the brand's best-selling lifestyle "
                   "shoes since.",
                   "Most pairs are white leather with a colored N and heel tab, so the style code is the quickest way "
                   "to tell one colorway from another."],
         "bullets": ["Style code: on the label inside the tongue and on the box. The adult code begins BB550, followed "
                     "by letters and a digit for the colorway: BB550WT1 is the White/Green pair.",
                     "Women's pairs: they are often sold under a separate code with their own sizing, so say whether "
                     "your pair is a men's or women's size.",
                     "Collaborations: pairs made with Aimé Leon Dore and other partners carry their branding on the "
                     "tongue, heel or insole, and sell above the ranges here.",
                     "Box label: should show the same style code and size as the tongue label."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["The 550 is mostly white leather on a white rubber cupsole, so wear and dirt show clearly, and both "
                   "move the price."],
         "bullets": ["Toe creasing: the 550's toe creases readily, and deep creases put a pair in the worn row.",
                     "Yellowing on the leather and sole, which even stored pairs can develop.",
                     "Scuffs on the toe and heel, and dirt in the perforations on the toe box.",
                     "Peeling or scuffed N logos and heel tabs.",
                     "Worn tread and heel drag.",
                     "No box, or a box whose label does not match."],
         "table": []},
        {"h2": "How to work out what your 550s are worth",
         "paras": ["Most general-release 550s now sell near or below retail, so condition and colorway decide where "
                   "yours lands."],
         "bullets": ["Find the style code on the tongue label and search it.",
                     "Check recent StockX or GOAT sales for deadstock pairs of that code.",
                     "For a worn pair, compare sold eBay and Depop listings for worn pairs.",
                     "Wipe the leather and midsole and clean the perforations before you photograph them, and show any "
                     "creasing or yellowing honestly.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []}],

    "north-face-nuptse-700": [
        {"h2": "How to identify your Nuptse",
         "paras": ["The North Face first made the Nuptse in 1992. The jacket on most resale sites today is the 1996 "
                   "Retro Nuptse, a reissue of the mid-90s version, filled with 700-fill goose down and finished in "
                   "shiny ripstop nylon.",
                   "The 700 in the name is the down's fill power, a measure of how much it lofts. The jacket's hood "
                   "stows away inside the collar, so a Nuptse that seems to have no hood may simply have it zipped "
                   "away."],
         "bullets": ["Care label: inside the jacket. It shows the style number, which begins NF0A, the fill and the "
                     "fabric. Search the style number to find the exact model and color.",
                     "Down label: The North Face certifies its down to the Responsible Down Standard, and the label "
                     "says so.",
                     "Logos: an embroidered logo on the left chest and another on the back of the right shoulder. On a "
                     "genuine jacket the letters are crisp, evenly spaced and do not run into each other.",
                     "Women's, kids' and vest versions: each has its own style number. Say which you have.",
                     "Vintage jackets from the 1990s: older labels and colorways draw collectors. Photograph the label if "
                     "the jacket is old."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["A Nuptse is worth what its down is worth. Check the loft and the shell before you grade it."],
         "bullets": ["Flat or clumped down: shake the jacket and look for empty baffles. A wash and a low tumble dry "
                     "with dryer balls often restores the loft.",
                     "Feathers poking through or leaking from seams.",
                     "Tears, burns and repair patches on the nylon shell.",
                     "Dirt and shine on the cuffs, collar and hem, where the shell picks up skin oil.",
                     "Sticking or broken zips and missing pulls.",
                     "Fading, especially on black jackets."],
         "table": []},
        {"h2": "How to work out what your Nuptse is worth",
         "paras": ["Replicas are common, so the price of a used Nuptse depends on how well your listing shows it is "
                   "real as much as on condition."],
         "bullets": ["Find the style number on the care label and search it with the word sold.",
                     "Compare sold listings on eBay, Grailed and Depop for the same model, color and size.",
                     "Photograph both logos, the care label, the down label, the zip pulls and any wear.",
                     "List from October, when buyer searches start to climb ahead of winter.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []}],

    "vintage-band-t-shirt": [
        {"h2": "How to tell if a band tee is really vintage",
         "paras": ["Reprints copy the graphics of old tour shirts, dates and all, so the print is the least reliable "
                   "clue. The construction and the tag tell you more. Read them together."],
         "bullets": ["Single stitch: most T-shirts made in the US until the mid-1990s have a single row of stitching "
                     "on the sleeve and bottom hems. A double row points to a later shirt. Some later shirts are single "
                     "stitched, so this is a clue, not proof.",
                     "Tag brand: tags such as Brockum, Giant, Winterland, Screen Stars, Hanes and Fruit of the Loom are "
                     "common on 1980s and 1990s band shirts. Modern blank brands point to a reprint.",
                     "Copyright line: the date printed near the graphic is the date of the artwork, not of the shirt. A "
                     "reprint often carries the original year.",
                     "Tour dates: a back print listing cities and dates is a good sign, but check the dates match the "
                     "real tour.",
                     "Fabric: many 1980s shirts are thin, soft cotton-polyester blends, and the print has worn into the "
                     "fabric rather than sitting on top of it."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Wear can add character on a band tee, and some buyers want a thrashed shirt. What costs money is "
                   "damage that makes the shirt hard to wear or hard to date."],
         "bullets": ["Armpit and collar stains.",
                     "A cut or missing tag: the shirt loses the clue that dates it, and buyers pay less.",
                     "Cracked or peeling prints, unless the wear looks even and natural.",
                     "Shrinking, a stretched collar or an altered shape, such as a crop or cut sleeves.",
                     "Small sizes: larger sizes generally bring more.",
                     "Large holes and tears that are not part of a worn-in look."],
         "table": []},
        {"h2": "How to work out what your band tee is worth",
         "paras": ["The band and the tour decide most of the price. The same tag, stitching and condition can be worth "
                   "$30 on one shirt and hundreds on another."],
         "bullets": ["Identify the band, tour and year from the print, then check the construction and tag to see "
                     "whether the shirt is from that time.",
                     "Measure it laid flat: pit to pit and top of the collar to the hem. Vintage sizes run small, so "
                     "buyers go by measurements.",
                     "Compare sold listings on eBay and Depop for the same shirt, not just the same band.",
                     "Photograph the front and back prints, the tag, the hem stitching and any damage.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []}],

    "maison-margiela-replica-sneakers": [
        {"h2": "Replica is the name, not a warning",
         "paras": ["Maison Margiela calls this shoe the Replica. The house has a Replica line of pieces copied from "
                   "existing ones, and the sneaker copies the German Army Trainer, the training shoe of the German "
                   "army. So a genuine pair says Replica on it, and a listing that calls it a Replica is not "
                   "admitting to a fake.",
                   "Buyers still get confused, and some search for it as the Margiela GAT. Put Maison Margiela, Replica "
                   "and GAT in your title, and say in the description that the pair is genuine. Many other brands sell "
                   "GAT-style trainers too, and those sell for a fraction of what the Margiela pair does."],
         "bullets": [],
         "table": []},
        {"h2": "How to identify your Replicas",
         "paras": ["The low top in white leather with suede panels and a gum sole is the version most people know. It "
                   "also comes as a high top, in other colors and in canvas, and buyers search for each by name."],
         "bullets": ["Four stitches: four short white stitches on the back of the heel, the house's signature, which "
                     "also appear on its clothes.",
                     "Numbered label: Margiela's label lists the numbers 0 to 23 with one circled. For shoes it is 22.",
                     "Made in Italy: genuine pairs say so inside the shoe. Check it against the size and the label.",
                     "Upper: smooth leather with suede panels on the classic pair. Name the materials and the color in "
                     "your listing.",
                     "Sole: a gum rubber sole, which darkens with age like any gum sole.",
                     "Size: Margiela uses European sizes. Give the size from the shoe and the US size you think it fits "
                     "like, and say whether it is men's or women's."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["White leather and gum rubber show every mile, and buyers paying a few hundred dollars look closely. "
                   "Grade the pair in daylight, from every side."],
         "bullets": ["Creasing across the toe and scuffs on the white leather.",
                     "Dirty, matted or stained suede, which is hard to clean without changing its color.",
                     "A darkened or worn-down gum sole, especially at the heel.",
                     "A worn heel lining or insole, where the label and the Made in Italy marking can rub away.",
                     "No box and no dust bag: the pair still sells, but buyers trust it less.",
                     "Photos that hide the heel stitches or the label: buyers assume the worst and offer less."],
         "table": []},
        {"h2": "How to work out what your Replicas are worth",
         "paras": ["Asking prices on eBay run well above what pairs sell for, so start from sold listings."],
         "bullets": ["Search sold listings on Grailed and eBay for the same version: low or high top, the same "
                     "materials and the same color.",
                     "Compare pairs in the same condition as yours, not the cleanest pair you can find.",
                     "Clean the leather and the sole, and brush the suede, before you photograph them.",
                     "Photograph both sides, the toe, the heel stitches, the soles, the label, the size and the box.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []},
        {"h2": "Where to sell Margiela Replicas",
         "paras": ["Designer sneakers sell best where buyers already shop for designer clothes."],
         "bullets": ["Grailed: the main resale site for menswear designers, and the natural home for this pair.",
                     "eBay: the most buyers, and the easiest place to check what pairs have sold for.",
                     "Vinted: in Europe and the UK, with many buyers who know the shoe.",
                     "Depop: worth trying for clean pairs in smaller sizes and in colors."],
         "table": []}],

    "stone-island-hoodie": [
        {"h2": "How to identify your Stone Island hoodie",
         "paras": ["Stone Island is an Italian label, founded in 1982, and its compass badge is the reason its "
                   "sweatshirts resell well. The badge is buttoned onto the left sleeve, so it can be taken off, lost "
                   "or swapped, and buyers look at it before anything else."],
         "bullets": ["Badge: the compass patch on the left sleeve, fixed with two buttons. On most pieces it is green "
                     "and yellow; some lines, such as Ghost pieces, use a badge in the same color as the garment.",
                     "Back of the badge: buyers want to see it as well as the front, so photograph both.",
                     "Neck label and inner labels: the inner labels carry the article number, the size and the care "
                     "instructions. Search the article number to find the piece and its color.",
                     "Authenticity code: recent pieces carry a Certilogo code on a label inside, which a buyer can check "
                     "on Certilogo's website. Show it in a photo.",
                     "Size: give the tag size and the measurements laid flat, pit to pit and top to hem.",
                     "Junior: Stone Island Junior is the children's line, and it sells for less than adult sizes."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Many Stone Island sweatshirts are garment dyed, which gives the color its depth and is also why it "
                   "fades with washing. Check the color against the inside of a seam, where it fades least."],
         "bullets": ["A missing badge, or a badge missing a button: the biggest single drop in price.",
                     "Fading, especially across the shoulders and on the cuffs.",
                     "Pilling, bobbling and worn cuffs and hems.",
                     "Stains, and holes in the hood or pocket.",
                     "Cut or faded inner labels, which make the piece harder to trust."],
         "table": []},
        {"h2": "How to work out what your hoodie is worth",
         "paras": ["Retail for a Stone Island hoodie runs roughly $300 to $450, and a used one in good condition sells "
                   "for well under that. Start from sold listings, not asking prices."],
         "bullets": ["Search sold listings on Grailed, eBay and Vinted for the same style and color.",
                     "Compare hoodies with the badge only against others with the badge.",
                     "Wash it as the care label says before you photograph it, and button the badge on straight.",
                     "Photograph the front, the back, the badge from both sides, the labels and the authenticity code.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []},
        {"h2": "Where to sell a Stone Island hoodie",
         "paras": ["Stone Island has a big following in Europe and the UK, so sites with European buyers do well for it."],
         "bullets": ["Grailed: designer menswear buyers, and a good place to check sold prices.",
                     "eBay: the most buyers, in the US and the UK.",
                     "Vinted: in Europe and the UK, with plenty of Stone Island buyers.",
                     "Depop: worth trying for clean pieces in popular colors."],
         "table": []}],
}

# The guide-specific half of each "How these prices were set" section.
PRICE_NOTES = {
    "lululemon-align-leggings": ("The table describes Align pants and leggings in standard colors, sold complete with "
                                 "their tags, in the US. Limited and discontinued colors can sell above it, and Align "
                                 "shorts and crops usually sell below it."),
    "ray-ban-wayfarer-sunglasses": ("The table describes current Original and New Wayfarers with their original lenses, "
                                    "in the US. Vintage Bausch & Lomb pairs and limited editions can sell above it."),
    "nike-air-max-90": ("The table describes general-release Air Max 90s in adult sizes, in the US. Collaborations and "
                        "limited colorways can sell well above it, and kids' sizes below it."),
    "levis-501-vintage": ("The table describes complete pairs in wearable condition, in the US. Big E and selvedge "
                          "pairs, and early pairs in rare sizes, can sell well above the vintage row."),
    "air-jordan-1": ("The table describes general-release Jordan 1s in adult sizes, in the US. Sought-after Retro High "
                     "OG colorways sell above it, and some sell for several times the top figure."),
    "nike-dunk-low": ("The table describes general-release Dunk Lows such as the Panda, in adult sizes, in the US. SB "
                      "and limited pairs can sell well above it."),
    "adidas-samba": ("The table describes Samba OGs in the classic colors, in the US. Collaborations and limited colors "
                     "can sell above it."),
    "new-balance-550": ("The table describes general-release 550s in adult sizes, in the US. Collaborations can sell "
                        "well above it."),
    "north-face-nuptse-700": ("The table describes genuine 1996 Retro Nuptse jackets in adult sizes, in the US. Vests "
                              "and kids' jackets usually sell below it, and rare colorways above it."),
    "vintage-band-t-shirt": ("The table describes original shirts from the 1980s and 1990s, in the US. Shirts from the "
                             "most sought-after bands and tours can sell for many times the top figure, and the band "
                             "matters more than any other detail."),
    "maison-margiela-replica-sneakers": ("The table describes genuine low-top Replicas in adult sizes, in the US. High "
                                         "tops and collaborations can sell differently. As a check, asking prices for "
                                         "used pairs on eBay in the US on 27 December 2026 ran from about $160 to $600, "
                                         "with a middle of about $325; those are asking prices, not sales, and sold "
                                         "pairs go for less."),
    "stone-island-hoodie": ("The table describes genuine adult hoodies with the badge, in the US. A hoodie without its "
                            "badge, and Stone Island Junior pieces, usually sell below it."),
}

# Asked after each guide's own `faqs`, in the accordion and the FAQPage schema.
FAQS = {
    "lululemon-align-leggings": [
        ("Do used Lululemon Align leggings sell well?",
         "Yes. They are among the most traded activewear items on Poshmark and Mercari. Pairs in standard colors with "
         "no pilling sell fastest; photograph the size dot, the rip tag and the seat so buyers can judge them."),
        ("Do Align leggings pill?",
         "They can. Nulu is a soft, brushed fabric, and it pills where it rubs, mostly on the inner thighs and seat. "
         "Light pilling puts a pair in the good row of the table; heavy pilling or thinning, in the worn row."),
    ],
    "ray-ban-wayfarer-sunglasses": [
        ("Where is the model number on Ray-Ban Wayfarers?",
         "On the inside of the arms, with the color code and size. RB2140 is the Original Wayfarer and RB2132 the New "
         "Wayfarer, and a marking like 50□22 means a 50 mm lens and a 22 mm bridge."),
        ("Are old Bausch & Lomb Ray-Bans worth more?",
         "Usually, yes. Ray-Bans made before Luxottica bought the brand in 1999 were made in the USA by Bausch & Lomb, "
         "and collectors pay more for them. Look for B&L on the frame and BL etched into the lens."),
    ],
    "nike-air-max-90": [
        ("Can you still wear old deadstock Air Max 90s?",
         "Sometimes not. The polyurethane midsole breaks down with age even if the pair was never worn, and an old "
         "pair can crumble on its first wear. Flex the midsole gently and look for cracks before you sell a pair as "
         "wearable."),
        ("Where is the style code on Air Max 90s?",
         "On the size tag inside the tongue, and on the box label if you have the box. Search it to find the exact "
         "release and what it has sold for."),
    ],
    "levis-501-vintage": [
        ("Does a big E red tab mean my Levi's are old?",
         "On an original pair, yes: Levi's changed the tab to a small e in 1971. But Levi's Vintage Clothing reissues "
         "carry big E tabs too, so check the care tags and the other details before calling a pair vintage."),
        ("How do I find out what my vintage Levi's are worth?",
         "Date the pair from the tab, the selvedge and the tags, measure the waist and inseam laid flat, and compare "
         "sold eBay listings for pairs of the same era and size."),
    ],
    "air-jordan-1": [
        ("Does a Jordan 1 Mid resell as well as a High?",
         "No. Mids are made in larger numbers and in a different shape from the original, so they usually sell for "
         "much less than Retro High OG pairs in a similar colorway."),
        ("Where is the style code on Air Jordan 1s?",
         "On the size tag inside the tongue, and on the box label. It identifies the exact release, which is what the "
         "price follows."),
    ],
    "nike-dunk-low": [
        ("What is the difference between a Nike SB Dunk and a regular Dunk Low?",
         "SB Dunks are made by Nike's skateboarding line, which started making Dunks in 2002. They have a thick, padded "
         "tongue and Nike SB branding, and many were limited releases that sell well above general-release pairs."),
        ("Are women's Dunks sized differently from men's?",
         "Yes. Nike's women's sizes run 1.5 above men's, so a women's 8.5 is a men's 7. Say which sizing your pair uses "
         "in the listing."),
    ],
    "adidas-samba": [
        ("Why is the gum sole on my Sambas turning yellow?",
         "Natural gum rubber darkens and yellows as it oxidizes, with wear and with time and light, so even unworn "
         "pairs change color. Show the sole clearly in your photos."),
        ("What is the difference between the Samba OG and the Samba ADV?",
         "The Samba OG is the classic shoe, with a suede T-toe and gum sole. The Samba ADV is Adidas Skateboarding's "
         "version, built for skating. They have different style codes and sell for different prices."),
    ],
    "new-balance-550": [
        ("Where is the style code on New Balance 550s?",
         "On the label inside the tongue and on the box. Adult codes begin BB550; the White/Green pair, for example, is "
         "BB550WT1."),
        ("Should I clean my 550s before selling them?",
         "Yes. Wipe the leather and midsole with mild soap and water and clean the toe perforations. Yellowing on the "
         "rubber often will not come out, so show it honestly."),
    ],
    "north-face-nuptse-700": [
        ("Can I wash a Nuptse before selling it?",
         "Usually, yes. Follow the care label, use a cleaner made for down, and tumble dry on low with dryer balls to "
         "break up clumps. A clean jacket with full loft photographs and sells better."),
        ("Where is the style number on a North Face jacket?",
         "On the care label inside the jacket. North Face style numbers begin NF0A; search it to confirm the model and "
         "color."),
    ],
    "vintage-band-t-shirt": [
        ("Does single stitching mean a T-shirt is vintage?",
         "Not on its own. Most US-made T-shirts had single-stitched hems until the mid-1990s, but some later shirts do "
         "too. Check the tag brand and the print as well."),
        ("How should I measure a vintage band tee?",
         "Lay it flat and measure pit to pit across the chest, then from the top of the collar to the bottom hem. "
         "Vintage sizes run small, so buyers go by these numbers rather than the tag."),
    ],
    "maison-margiela-replica-sneakers": [
        ("What do the four stitches on Margiela Replicas mean?",
         "They are the house's signature. Maison Margiela's labels are attached with four white stitches, and on the "
         "Replica sneaker the four stitches show on the back of the heel."),
        ("What does the number 22 on Margiela shoes mean?",
         "Margiela's label lists the numbers 0 to 23, and the circled one says which line a piece belongs to. 22 is "
         "shoes."),
    ],
    "stone-island-hoodie": [
        ("Can I check a Stone Island authenticity code?",
         "On recent pieces, yes. They carry a Certilogo code on a label inside, which can be checked on Certilogo's "
         "website. Older pieces may not have one, so buyers look at the badge and labels instead."),
        ("Why does my Stone Island hoodie look faded?",
         "Many Stone Island sweatshirts are garment dyed, and the color fades with washing and sunlight. Light fading "
         "puts a hoodie in the good row of the table; heavy fading, in the worn row."),
    ],
}


# The 2026-12-28 batch, kept in one file per kind of item.
import guide_sections_bags, guide_sections_home, guide_sections_outer, guide_sections_wear  # noqa: E402

for _batch in (guide_sections_bags, guide_sections_outer, guide_sections_wear, guide_sections_home):
    for _mine, _theirs in ((SECTIONS, _batch.SECTIONS), (PRICE_NOTES, _batch.PRICE_NOTES), (FAQS, _batch.FAQS)):
        assert not set(_mine) & set(_theirs), set(_mine) & set(_theirs)
        _mine.update(_theirs)
