"""Long-form sections for the five English handbag /worth guides, in the shape of guide_sections.py.

Louis Vuitton Neverfull, Michael Kors, Kate Spade, Vera Bradley and Longchamp
Le Pliage (December 2026). Each was a ~400-word page from the one template;
these add what the searches that reach them ask: how to tell which bag you
have and whether it is genuine, what lowers the price, how to price it and
where it sells. The dicts have exactly the shapes guide_sections.py documents
(SECTIONS, PRICE_NOTES, FAQS), keyed by slug.

English only, like guide_sections.py. Only well-known, checkable facts are
here; anything a reference could not confirm was left out rather than hedged.
No price in the text contradicts a guide's table.
"""

SECTIONS = {
    "louis-vuitton-neverfull": [
        {"h2": "How to identify your Neverfull",
         "paras": ["Louis Vuitton introduced the Neverfull in 2007. It is an open-top tote with side laces that cinch "
                   "the bag narrower, and it has stayed in production since, so buyers need to know which size, canvas "
                   "and version you have before they can price it.",
                   "Neverfulls come in three sizes: PM (small), MM (medium) and GM (large). The MM is the one most "
                   "buyers want. Measure the bag if you are not sure, and give the size in your title."],
         "bullets": ["Canvas: Monogram is the brown canvas with the LV logo; Damier Ebène is the brown checkerboard; "
                     "Damier Azur is the cream and grey checkerboard. Epi leather and limited editions also exist.",
                     "Trim: Monogram and Damier Azur bags have natural vachetta leather handles and trim, which start "
                     "pale and darken with use. Damier Ebène bags have dark brown trim instead.",
                     "Older or newer model: bags from 2007 to about 2014 have a lining printed with a calligraphy-style "
                     "logo and flowers, beige in Monogram and Azur and red in Ebène. The newer model has a plain striped "
                     "lining in many colors, and the logo under the zip pocket reads Maison Fondée en 1854.",
                     "Pouch: the newer model comes with a detachable zip pouch that clips inside or can be carried on "
                     "its own. Older bags never had one, so a missing pouch matters only on a newer bag.",
                     "Date code or chip: bags made before about March 2021 carry a stamped date code inside; later ones "
                     "carry a microchip instead. The FAQ below explains how to read a code."],
         "table": [("Size", "Approximate size (length x height x width)"),
                   ("PM", "11.2 x 8.7 x 5.1 in"),
                   ("MM", "12.5 x 11.5 x 6.5 in"),
                   ("GM", "15.6 x 12.8 x 7.9 in")]},
        {"h2": "What lowers the price",
         "paras": ["The canvas on a Neverfull is tough and rarely wears through. The leather is where the bag shows its "
                   "age, and it is the first thing buyers ask to see."],
         "bullets": ["Vachetta damage: water spots, dark stains, cracks along the handle edges and frayed or split "
                     "handles. An even honey patina is fine; blotchy darkening is not.",
                     "Edge glazing: the sealed edges of the handles and trim can crack and peel.",
                     "Worn corners: rubbing at the four bottom corners can wear through the canvas.",
                     "Interior stains and pen marks on the light lining, and a broken or stiff zip pocket.",
                     "A missing zip pouch on a newer bag, and no dust bag or receipt.",
                     "Smells: smoke and perfume soak into the lining and the leather, and buyers ask about them."],
         "table": []},
        {"h2": "How to work out what your Neverfull is worth",
         "paras": ["Size, canvas and the state of the leather decide most of the price. Put your bag in the right group "
                   "first, then compare it with bags in that group that sold."],
         "bullets": ["Identify it: size, canvas, older or newer model, and the lining color.",
                     "Grade the leather in daylight: handles, edges, the trim around the top and the side laces.",
                     "Compare sold listings, not asking prices, for the same size and canvas on eBay and on sites such "
                     "as The RealReal and Vestiaire Collective.",
                     "Photograph the front and back, all four corners, both handles close up, the lining, the heat stamp, "
                     "the date code if there is one and the pouch.",
                     "Keep any receipt or proof of purchase with the bag: it is the strongest proof you can offer.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []},
        {"h2": "Where to sell a Neverfull",
         "paras": ["Buyers of a bag at this price want it authenticated, so the best places to sell are the ones that "
                   "check it for them."],
         "bullets": ["The RealReal and Vestiaire Collective: they authenticate bags and handle the sale, for a larger "
                     "share of the price.",
                     "eBay: the most buyers, and in the US its Authenticity Guarantee covers Louis Vuitton bags over "
                     "$500.",
                     "Poshmark: luxury items above a set price go through its own authentication before they reach the "
                     "buyer.",
                     "A local luxury consignment shop: quick, but usually the lowest payout."],
         "table": []}],

    "michael-kors-handbag": [
        {"h2": "How to identify your Michael Kors bag",
         "paras": ["Michael Kors bags come from two lines. MICHAEL Michael Kors, launched in 2004, is the line most bags on "
                   "resale sites belong to. Michael Kors Collection is the designer's higher-priced line, sold since "
                   "1981, and its bags resell for far more than the ranges here.",
                   "Within MICHAEL Michael Kors, buyers search by style name, so find it before you list. The style name, "
                   "the material and the color are what a listing title needs."],
         "bullets": ["Interior tags: most bags have small white tags sewn along an inside seam. One shows the style "
                     "number, which you can search to find the style name; another says where the bag was made.",
                     "Material: Saffiano is a stiff leather with a fine crosshatch texture that resists scratches. "
                     "Signature bags are coated canvas printed with the MK logo, with leather trim. Say which yours is.",
                     "Common styles: the Jet Set (totes and crossbodies, often in Signature canvas), the Selma (a "
                     "structured satchel) and the Hamilton (a satchel with belted straps and a padlock charm).",
                     "Hardware: the MK logo, the name on the zipper pulls and the engraved buckles should be crisp and "
                     "evenly spaced, on solid metal.",
                     "Lining: many bags have a lining printed with the MK logo. Its condition is part of the grade."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Michael Kors bags sell in large numbers, so buyers can skip a bag with any visible fault and find "
                   "another. Small faults move the price more than you might expect."],
         "bullets": ["Corner wear: rubbed or peeling corners are the most common fault, on leather and coated canvas "
                     "alike.",
                     "Handle wear: darkened, cracked or peeling handles and strap edges.",
                     "Worn plating: gold or silver finish rubbing off the logo, the feet or the zipper pulls.",
                     "Pen marks, makeup and stains in the lining.",
                     "Missing parts: the crossbody strap, the padlock charm or the key on a Hamilton.",
                     "Cracking on Signature canvas, which shows first where the bag folds."],
         "table": []},
        {"h2": "How to work out what your bag is worth",
         "paras": ["Asking prices for Michael Kors bags run well above what they sell for, because so many are listed. "
                   "Price from sold listings and expect offers."],
         "bullets": ["Find the style name from the tag or the shape, and note the size, material and color.",
                     "Search sold listings on Poshmark, Mercari and eBay for the same style and material.",
                     "Compare bags in the same condition as yours: corners, handles and lining.",
                     "Wipe the bag clean and photograph the front, back, base, corners, handles, hardware and the inside "
                     "tags.",
                     "Price near the middle of what similar bags sold for if you want it to sell quickly.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []},
        {"h2": "Where to sell a Michael Kors bag",
         "paras": ["These are everyday bags, so the sites where people shop for everyday clothes suit them best."],
         "bullets": ["Poshmark: a large audience for Michael Kors, and offers are part of how it works.",
                     "Mercari: quick to list, with many buyers for bags at these prices.",
                     "eBay: the most buyers, and the easiest place to check sold prices.",
                     "Facebook Marketplace: local sales with no shipping and no seller fee on local pickup.",
                     "Michael Kors Pre-Loved: the brand's own resale site, where members of its KORSVIP program can sell "
                     "pieces they no longer use."],
         "table": []}],

    "kate-spade-handbag": [
        {"h2": "How to identify your Kate Spade bag",
         "paras": ["Kate and Andy Spade founded the brand in New York in 1993, and its early fame came from simple nylon "
                   "bags such as the boxy Sam satchel. Tapestry, which also owns Coach, bought the company in 2017.",
                   "Bags from 2000 on usually read kate spade new york. Before 2019 the name was in lowercase serif type "
                   "with NEW YORK in small capitals beneath, beside a small solid spade. Newer bags often carry a "
                   "larger, rounded spade."],
         "bullets": ["Name tag or stamp: on leather bags the name is embossed or stamped into the leather. On nylon and "
                     "fabric bags it is a patch or label stitched on all sides, not glued.",
                     "Style number: a small white tag inside, often in a pocket, carries the style number. Search it to "
                     "find the style name and when it was sold.",
                     "Full price or outlet: a style number beginning with W usually means a bag made for Kate Spade "
                     "outlet stores. A solid spade is more often seen on full-price bags and an outline spade on outlet "
                     "ones, but that rule has exceptions.",
                     "Country of origin: a tag sewn into an interior seam says where the bag was made.",
                     "Material: Saffiano leather, pebbled leather, nylon or fabric. Name it in your title."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Most Kate Spade bags are light colors or crisp leather, and both show wear quickly. Check the bag in "
                   "daylight from every side."],
         "bullets": ["Corner scuffs and rubbed edges, the first place leather and nylon wear.",
                     "Darkened handles, where hands and skin oils discolor the leather.",
                     "Stains, pen marks and makeup inside, especially on light linings.",
                     "Color transfer from jeans on the back of a pale bag.",
                     "Scratched or tarnished hardware and a loose or worn spade logo.",
                     "A missing strap, dust bag or tags, which buyers notice on a bag sold as like new."],
         "table": []},
        {"h2": "How to work out what your Kate Spade bag is worth",
         "paras": ["Two bags that look alike can sell for quite different prices, so start from the style, not from the "
                   "brand."],
         "bullets": ["Find the style name from the style number, and note the size, material and color.",
                     "Search sold listings on Poshmark, Mercari and eBay for that style, and compare bags in the same "
                     "condition.",
                     "Keep the tags on anything unused: new-with-tags bags sell for noticeably more.",
                     "Clean the outside and inside before you photograph it, and show the front, back, base, corners, "
                     "handles, the logo and the inside tags.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []},
        {"h2": "Where to sell a Kate Spade bag",
         "paras": ["Kate Spade sells best where buyers already look for everyday designer bags at modest prices."],
         "bullets": ["Poshmark: one of the biggest audiences for Kate Spade, with offers expected.",
                     "Mercari: simple listing and steady demand for current styles.",
                     "eBay: the most buyers, and good for older and discontinued styles.",
                     "Depop: worth trying for colorful, novelty and 1990s nylon pieces."],
         "table": []}],

    "vera-bradley-bag": [
        {"h2": "How to identify your Vera Bradley bag",
         "paras": ["Barbara Bradley Baekgaard and Patricia Miller started Vera Bradley in Fort Wayne, Indiana, in 1982, "
                   "and named it after Baekgaard's mother. The brand is known for quilted cotton bags in bright prints, "
                   "and each print has a name.",
                   "Buyers search by pattern name more than by style, so the pattern is what you need to find first. "
                   "Vera Bradley keeps a Retired Patterns Archive on its website, listing each pattern with the season "
                   "and year it came out."],
         "bullets": ["Pattern name: compare your fabric with the Retired Patterns Archive, or with the current patterns "
                     "if the bag is recent. Put the name in your title.",
                     "Pattern year: the archive gives a season and year, such as Fall 2010. Older patterns are what "
                     "collectors look for.",
                     "Style: give the style name if you know it, such as a duffel, tote, backpack or crossbody, and "
                     "measure the bag.",
                     "Material: most bags are quilted cotton. Vera Bradley has also made bags in microfiber and other "
                     "fabrics, which buyers search for separately.",
                     "Collaborations: patterns made with partners such as Disney are their own market. Name the "
                     "collaboration and the characters."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Quilted cotton is soft and washable, but it holds onto every sign of use. Look at the bag in daylight "
                   "and smell it before you grade it."],
         "bullets": ["Fading, especially on the front and the straps, where the sun reaches.",
                     "Pilling on the fabric where it rubs against clothes.",
                     "Frayed piping along the edges and the bottom corners.",
                     "Stains inside and out, and makeup in the lining.",
                     "Smells: cotton soaks up smoke, pets and perfume, and buyers ask about it.",
                     "Broken zippers and loose stitching on the straps.",
                     "Missing pieces: a detachable strap, or the matching pouch a set was sold with."],
         "table": []},
        {"h2": "How to work out what your bag is worth",
         "paras": ["Most current-pattern bags sell for modest prices, so the pattern and the condition do most of the "
                   "work."],
         "bullets": ["Find the pattern name and year, and the style and size.",
                     "Search sold listings on eBay and Poshmark for that pattern and style, not the brand alone.",
                     "Wash it only if the care tag says it is washable, and describe any fading honestly.",
                     "Photograph the bag in daylight so the colors are true, with close-ups of the corners, the piping, "
                     "the inside and any tags.",
                     "Sell matching pieces in the same pattern together: a bag with its wallet or pouch is easier to "
                     "sell than either alone.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []},
        {"h2": "Where to sell a Vera Bradley bag",
         "paras": ["Vera Bradley has a loyal following, and collectors search by pattern on the big marketplaces."],
         "bullets": ["eBay: the best place for retired patterns, because collectors search for them by name.",
                     "Poshmark: a large audience for current patterns and clean bags.",
                     "Mercari: quick sales for everyday bags.",
                     "Facebook Marketplace and Vera Bradley collector groups: local sales and buyers who know the "
                     "patterns."],
         "table": []}],

    "longchamp-le-pliage": [
        {"h2": "How to identify your Le Pliage",
         "paras": ["Philippe Cassegrain, son of Longchamp's founder, designed Le Pliage in 1993. The name comes from the "
                   "French word for folding: the nylon body folds down into a small square that the leather flap "
                   "snaps shut.",
                   "Le Pliage comes in many shapes and sizes, and buyers search for each by name. Find the shape, the "
                   "size and the line before you list."],
         "bullets": ["Shape: a tote has long handles that go over the shoulder; a handbag has short top handles. There "
                     "are also backpacks, pouches and travel bags.",
                     "Size: Longchamp uses letters, from XS to XL. Measure the bag and compare it with the size listed "
                     "on Longchamp's site.",
                     "Line: Le Pliage Original is the classic nylon bag; Le Pliage Green uses recycled materials; Le "
                     "Pliage Cuir and Le Pliage Xtra are leather. Name the line in your title.",
                     "Logo: a galloping horse and rider is embossed into the leather flap, and appears on the snap "
                     "with the Longchamp name.",
                     "Tag: there is no logo label inside. A small tag in a side seam says where the bag was made; most "
                     "Le Pliage bags are made in France.",
                     "Color: Longchamp names its colors, and the color is part of what buyers search."],
         "table": []},
        {"h2": "What lowers the price",
         "paras": ["Le Pliage is an everyday tote, and it wears in the same places on almost every bag. Turn it over "
                   "and look at the base first.",
                   "Buyers expect some wear on a bag they will carry every day. What they do not accept is wear they "
                   "find only after it arrives, so show every fault in the photos."],
         "bullets": ["Corner holes: the nylon at the four bottom corners rubs through, and holes there are the most "
                     "common fault.",
                     "Leather handles: peeling, cracking and darkening where hands hold them.",
                     "The leather flap: scuffs, peeling edges and a snap that no longer holds.",
                     "Stains and marks on the nylon, especially on light colors.",
                     "Pen marks, crumbs and stains inside.",
                     "A sticking or broken zipper."],
         "table": []},
        {"h2": "How to work out what your Le Pliage is worth",
         "paras": ["Le Pliage bags are common on resale sites, so the price follows the line, the size and the condition "
                   "of the corners and leather."],
         "bullets": ["Identify the shape, size, line and color.",
                     "Search sold listings on Poshmark, eBay and Mercari for the same shape and size, not just Le "
                     "Pliage.",
                     "Compare bags in the same condition, and be honest about the corners.",
                     "Clean the nylon and wipe the leather before you photograph it.",
                     "Photograph the front, back, base, all four corners, the handles, the flap, the snap and the tag "
                     "that says where it was made.",
                     "Or snap a photo with SnapWorth for an estimated range with a confidence level."],
         "table": []},
        {"h2": "Where to sell a Le Pliage",
         "paras": ["Le Pliage buyers want a practical bag at a fair price, so the large everyday marketplaces suit it."],
         "bullets": ["Poshmark: one of the biggest audiences for Longchamp in the US.",
                     "eBay: the most buyers, and the easiest place to check sold prices.",
                     "Mercari: quick sales for clean bags in popular colors.",
                     "Depop: worth trying for bright colors and smaller sizes.",
                     "Vinted: in Europe and the UK."],
         "table": []}],
}

PRICE_NOTES = {
    "louis-vuitton-neverfull": ("The table describes genuine Neverfulls in Monogram and Damier canvas, mostly the MM, in "
                                "the US. PM bags and older bags without a pouch usually sell below it, and limited "
                                "editions and bags with a receipt can sell above it."),
    "michael-kors-handbag": ("The table describes everyday MICHAEL Michael Kors bags in leather and Signature canvas, in "
                             "the US. Michael Kors Collection bags sell well above it, and small crossbodies and "
                             "wristlets often below it."),
    "kate-spade-handbag": ("The table describes used Kate Spade handbags in leather and nylon, in the US. New-with-tags "
                           "bags and sought-after styles can sell above it, and small accessories below it."),
    "vera-bradley-bag": ("The table describes Vera Bradley bags in quilted cotton, in the US. Large bags in sought-after "
                         "retired patterns can sell above it, and small pouches and wristlets below it."),
    "longchamp-le-pliage": ("The table describes nylon Le Pliage totes and handbags in the common sizes, in the US. "
                            "Leather Le Pliage bags can sell above it, and small pouches below it."),
}

# Asked after each guide's own `faqs`, in the accordion and the FAQPage schema.
FAQS = {
    "louis-vuitton-neverfull": [
        ("Which Neverfull size is worth the most?",
         "The MM is the size most buyers want, so it sells most easily. The GM is larger, and the PM usually sells for "
         "less. Measure your bag and give the size in the listing."),
        ("Does a Neverfull need its pouch to sell?",
         "Only if it is the newer model. Bags from about 2014 on came with a detachable zip pouch, and buyers pay less "
         "for one without it. Older Neverfulls never had a pouch."),
    ],
    "michael-kors-handbag": [
        ("What is the difference between MICHAEL Michael Kors and Michael Kors Collection?",
         "MICHAEL Michael Kors is the more affordable line, launched in 2004, and it makes most of the bags on resale "
         "sites. Michael Kors Collection is the designer's higher-priced line, and its bags resell for much more."),
        ("How do I find the name of my Michael Kors bag?",
         "Look for the small white tags inside the bag. One shows the style number; search it with the words Michael "
         "Kors to find the style name, then use that name in your listing."),
    ],
    "kate-spade-handbag": [
        ("How can I tell if my Kate Spade bag is from the outlet?",
         "Check the style number on the small white tag inside. A number beginning with W usually means the bag was "
         "made for the outlet stores. Price it from sold listings for that exact style either way."),
        ("Should the Kate Spade name be in capital letters?",
         "No. The brand writes kate spade in lowercase, usually with new york beneath it. A label with the name in "
         "capitals is a warning sign."),
    ],
    "vera-bradley-bag": [
        ("How do I find out what my Vera Bradley pattern is called?",
         "Compare the fabric with the Retired Patterns Archive on Vera Bradley's website, which lists each pattern by "
         "name with the season and year it came out. Current patterns are on the main shop pages."),
        ("Are old Vera Bradley bags worth more?",
         "Sometimes. Collectors look for certain retired patterns, but age alone does not raise the price. A sought-"
         "after pattern in clean, unfaded condition is what sells above the usual range."),
    ],
    "longchamp-le-pliage": [
        ("Where are Longchamp Le Pliage bags made?",
         "Most are made in France, and a small tag in the side seam says where yours was made. Photograph that tag for "
         "buyers."),
        ("Can a Le Pliage with holes in the corners be repaired?",
         "Holes in the nylon can be patched, but a repair shows, and buyers price the bag as worn either way. Describe "
         "the holes and photograph them rather than hiding them."),
    ],
}
