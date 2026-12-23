#!/usr/bin/env python3
"""Generate programmatic-SEO "resale value" pages for snapworth.eu.

Targets high-intent searches like "how much is a <item> worth to resell".
Outputs static HTML into website/worth/ (served at /worth/<slug> via cleanUrls),
a hub page at /worth, plus sitemap.xml + robots.txt. On-brand, self-contained,
with FAQ schema for rich results.

Run:  python3 website/seo/build_seo.py
"""
import html, pathlib, datetime, re, subprocess, sys

from campaigns import APP_ID, MissingProviderToken, app_store
import build_fees
import build_worth_i18n

ROOT = pathlib.Path(__file__).resolve().parents[1]          # website/
OUT = ROOT / "worth"
OUT.mkdir(parents=True, exist_ok=True)

SITE = "https://www.snapworth.eu"
# Every App Store link here is a campaign link, `app_store(ct)` from
# campaigns.py (#204): `worth_<slug>` on a guide, `worth_hub` on the hub, one
# value per page for both its links. The values and their pages are the
# campaign table in website/README.md, which check_store_links.py enforces.
# Smart App Banner. The product is iPhone-only and every CTA on every page is
# "download it from the App Store", so on iOS Safari this is the shortest path
# from a search result to an install — and it was on none of the 19 pages.
SMART_BANNER = f'<meta name="apple-itunes-app" content="app-id={APP_ID}">\n'
# Vercel Web Analytics: the same two tags index.html and support.html carry,
# cookieless, so no consent banner. 940d471 added them by hand to the two
# pages that existed then, and every page built since was generated without
# them, so the /worth guides and /guess could not be measured against each
# other or against the homepage. build_guess.py imports this.
ANALYTICS = ('<script>window.va=window.va||function(){(window.vaq=window.vaq||[]).push(arguments);};</script>\n'
             '<script defer src="/_vercel/insights/script.js"></script>\n')
TODAY = datetime.date.today().isoformat()
YEAR = datetime.date.today().year

# ── Item dataset ─────────────────────────────────────────────────────────────
# Ranges are typical US secondhand resale values, framed as guidance. The app is
# the tool for a photo-based estimate of their own item (that's the CTA).
ITEMS = [
    dict(slug="patagonia-better-sweater", name="Patagonia Better Sweater", cat="Clothing",
         intro="Patagonia's Better Sweater fleece is a resale staple — the brand's repair reputation and steady demand keep secondhand prices strong, especially in classic colorways.",
         conditions=[("Like new", "$65–$85"), ("Good", "$40–$60"), ("Worn / pilled", "$25–$38")],
         factors=["Colorway (classic neutrals and retro tones sell fastest)", "Size (M/L move quickest)", "Pilling and pet hair", "Zipper and cuff condition", "Whether it's a current or discontinued style"],
         platforms=["Poshmark", "eBay", "Grailed", "Depop"],
         faqs=[("Are older Patagonia fleeces worth more?", "Some discontinued colorways and vintage Synchilla pieces command a premium, but most Better Sweaters resell on condition and color rather than age."),
               ("Does Patagonia's warranty affect resale?", "Yes — Patagonia's Ironclad Guarantee and repair service give buyers confidence, which supports higher secondhand prices than comparable fleeces.")]),
    dict(slug="north-face-nuptse-700", name="The North Face Nuptse 700", cat="Clothing",
         intro="The North Face Nuptse 700 puffer is one of the most reliable flips in outerwear — its iconic status keeps resale values high, and buyer interest climbs sharply heading into winter.",
         conditions=[("Like new", "$160–$200"), ("Good", "$120–$150"), ("Worn", "$80–$110")],
         factors=["Colorway (black and bold retro colors lead)", "Real vs. replica (buyers scrutinize this heavily)", "Down loft and any leaks", "Zipper pulls and logo condition", "Season (search interest peaks in November–December in the US and UK)"],
         platforms=["Grailed", "eBay", "Depop", "Poshmark"],
         faqs=[("How do I tell a real Nuptse from a fake?", "Check the stitching on the logo, the RDS down tag, zipper quality, and the interior neck label. Replicas are common, so clear photos raise buyer trust and price."),
               ("When are buyers looking for puffers?", "Search interest for the Nuptse peaks in November and December in the US and UK (Google Trends, 2021–2026), so listing from October puts it in front of that demand.")]),
    dict(slug="levis-501-vintage", name="Vintage Levi's 501 Jeans", cat="Clothing",
         intro="Vintage Levi's 501s are a cornerstone of the resale market. Made-in-USA pairs, big-E tabs, and selvedge denim can push prices well above modern 501s.",
         conditions=[("Vintage / made in USA", "$60–$90"), ("Good modern pair", "$35–$55"), ("Worn / flawed", "$20–$30")],
         factors=["Made in USA vs. imported", "Big-E red tab (pre-1971)", "Selvedge denim", "Fades and repairs (some add value)", "Measured waist/inseam accuracy"],
         platforms=["eBay", "Depop", "Etsy", "Grailed"],
         faqs=[("What makes vintage Levi's valuable?", "Age markers like the big-E tab, single-stitch details, made-in-USA construction, and selvedge denim drive value. Natural fading is often a plus for vintage buyers."),
               ("Should I list jeans by tag size or measured size?", "Always include measured waist and inseam. Vintage sizing runs small and buyers filter by measurements, which reduces returns and raises trust.")]),
    dict(slug="carhartt-detroit-jacket", name="Carhartt Detroit Jacket", cat="Clothing",
         intro="The Carhartt Detroit Jacket is a workwear icon with crossover fashion demand. Broken-in and vintage pieces are especially sought after.",
         conditions=[("Vintage / union made", "$110–$150"), ("Good", "$70–$100"), ("Heavily worn", "$45–$65")],
         factors=["Union-made / vintage tags", "Blanket lining condition", "Fades and honest wear (often desirable)", "Color (brown duck is classic)", "Size availability"],
         platforms=["Grailed", "eBay", "Depop", "Poshmark"],
         faqs=[("Is worn-in Carhartt worth more?", "Often yes — faded, broken-in Detroit jackets are prized for their look, provided seams, zippers, and lining are intact."),
               ("How do I date a vintage Carhartt?", "Tag style, 'Union Made' labels, and construction details help date pieces. Older union-made jackets typically resell higher.")]),
    dict(slug="nike-air-max-90", name="Nike Air Max 90", cat="Shoes",
         intro="Nike Air Max 90s have deep, steady resale demand. Original and collaboration colorways can command a premium over general releases.",
         conditions=[("Deadstock / unworn", "$90–$120"), ("Good", "$55–$80"), ("Used", "$40–$50")],
         factors=["Colorway and collaborations", "Deadstock vs. worn", "Original box included", "Sole and midsole condition", "Size (popular sizes sell faster)"],
         platforms=["StockX", "eBay", "GOAT", "Depop"],
         faqs=[("Does the original box matter for sneakers?", "Yes — the original box, especially with the label, adds value and buyer confidence, particularly for deadstock pairs."),
               ("Which Air Max 90 colorways resell best?", "Original 'Infrared', triple black/white, and limited collaborations tend to hold value best.")]),
    dict(slug="lululemon-align-leggings", name="Lululemon Align Leggings", cat="Clothing",
         intro="Lululemon Align leggings have one of the strongest resale markets in activewear, thanks to high retail prices and loyal demand for specific colors.",
         conditions=[("Like new", "$45–$60"), ("Good", "$32–$44"), ("Worn / pilled", "$20–$28")],
         factors=["Color (rare/discontinued colors spike)", "Inseam length", "Pilling and piling on the waistband", "Size dot / rip tag present", "Overall stretch and opacity"],
         platforms=["Poshmark", "Mercari", "eBay", "Depop"],
         faqs=[("Why do some Align colors sell for more?", "Discontinued or limited seasonal colors become collectible, and demand can exceed the original retail price."),
               ("How do I prove Align leggings are authentic?", "Show the size dip tag inside and the rip tag with the style number. Clear tag photos reduce counterfeit concerns and raise price.")]),
    dict(slug="dr-martens-1460-boots", name="Dr. Martens 1460 Boots", cat="Shoes",
         intro="Dr. Martens 1460 boots resell well because they're built to last and expensive new. Made-in-England and vintage pairs fetch the most.",
         conditions=[("Made in England / vintage", "$85–$110"), ("Good", "$55–$75"), ("Worn", "$40–$50")],
         factors=["Made in England vs. current production", "Sole wear and resoles", "Leather cracking", "Size", "Original laces and box"],
         platforms=["eBay", "Depop", "Grailed", "Poshmark"],
         faqs=[("Are older Dr. Martens better for resale?", "Vintage and made-in-England pairs are prized for quality and typically resell higher than current mass-produced versions."),
               ("Do scuffed Docs still sell?", "Yes — broken-in leather is part of the appeal, as long as the soles and stitching are solid.")]),
    dict(slug="coach-leather-handbag", name="Coach Leather Handbag", cat="Bags",
         intro="Coach leather handbags are a reliable resale category. Vintage 'Made in USA' bags and full-leather styles outperform coated-canvas pieces.",
         conditions=[("Vintage leather / excellent", "$110–$150"), ("Good", "$60–$95"), ("Worn", "$40–$55")],
         factors=["Full leather vs. coated canvas", "Vintage 'Made in USA' creed patch", "Hardware tarnish", "Interior condition and smell", "Authenticity (serial/creed)"],
         platforms=["Poshmark", "eBay", "Mercari", "Vestiaire"],
         faqs=[("Are vintage Coach bags valuable?", "Many vintage all-leather Coach bags (e.g. the Willis or Bonnie Cashin era) resell well above modern coated-canvas styles."),
               ("How do I authenticate a Coach bag?", "Check the interior creed patch and serial number, stitching quality, and hardware. Photos of these details raise buyer trust and price."),
               ('How much should I sell my Coach bag for?', 'Price it from recent sold listings for the same model, material and condition, then list a little above the middle of those sales to leave room for offers. Most used Coach bags land between $40 and $150; full-leather vintage and current leather styles like the Tabby and Rogue can go higher.'),
               ('Do Coach crossbody bags hold their value?', 'Leather crossbodies hold value reasonably well: a current Tabby crossbody commonly resells for around $90–$220, and small vintage leather styles such as the Dinky often bring $50–$175. Signature-canvas and outlet crossbodies usually sell for much less.'),
               ('Does minor wear matter on a secondhand Coach bag?', "A little, not a lot. Light scuffs and normal softening of the leather are expected on vintage Coach and still leave a bag in the good range. Cracked or dry leather, stains in the lining, broken hardware or a missing strap matter far more. Show any wear clearly in photos so buyers don't ask for a discount later."),
               ('What is the best place to sell Coach purses online?', 'eBay usually reaches the most buyers and suits vintage leather Coach; Poshmark and Mercari work well for current styles. For a high-value bag, a consignment site can get a better price in return for a larger fee.')],
         sections=[{'h2': 'Coach models and what they resell for',
                    'paras': ['Most used Coach bags sell in the $40–$150 range, but the model matters more than the logo. '
                              'Older all-leather bags and a few current leather lines sell well above that, while '
                              'signature-canvas and outlet pieces usually sell below it. These are typical US sold prices for '
                              'complete bags in good condition; excellent examples and sought-after colors sit at the top.',
                              'Current styles such as the Tabby and Rogue are the exception to the overall range: they are '
                              'recent, full-price leather bags, so they resell higher than most vintage Coach.'],
                    'bullets': [],
                    'table': [('Model', 'Typical used price'),
                              ('Rogue (current, leather)', '$300–$650'),
                              ('Tabby 20 / Tabby 26 (current)', '$90–$220'),
                              ('Bonnie Cashin era (1962–1974)', '$175–$600+'),
                              ('Vintage Willis', '$80–$200'),
                              ('Vintage Court bag', '$50–$150 (restored up to about $200)'),
                              ('Signature C canvas (2000s)', '$20–$60'),
                              ('Outlet-made styles', '$15–$50')]},
                   {'h2': 'How to work out what your Coach bag is worth',
                    'paras': ['You can get a realistic number in a few minutes by identifying the bag and then comparing it '
                              'with bags like it that actually sold.'],
                    'bullets': ['Find the model: read the creed patch inside the bag. On most bags made from 1994 on, the last '
                                'four or more digits after the dash are the style number — search "Coach" plus that number to '
                                'find the model name.',
                                'Check the material: full leather is worth noticeably more than coated signature canvas with '
                                'leather trim.',
                                'Grade the condition honestly: look at corners, handle edges, strap attachments, the lining, '
                                'hardware and any smell. Dry or cracked leather puts a bag at the bottom of its range.',
                                "Note what's included: the original detachable strap, hang tag and dust bag all help.",
                                'Compare sold prices, not asking prices: on eBay, filter to Sold items; on Poshmark and '
                                'Mercari, filter to sold listings. Use the middle of what you find, not the highest outlier.',
                                'Or snap a photo with SnapWorth for an estimated range with a confidence level.'],
                    'table': []},
                   {'h2': 'How to tell how old a Coach bag is',
                    'paras': ['The creed patch — the stamped leather square inside most Coach bags — is the quickest way to '
                              'date one. Coach has never published a key, so collector guides agree on the layouts but can '
                              'differ by a year here and there.',
                              'A creed number on its own does not prove a bag is genuine: counterfeits often copy real '
                              'numbers, so check stitching, leather and hardware too.'],
                    'bullets': ['Made in New York City or Made in the United States on the creed: older production, which '
                                'generally sells for more.',
                                '1960s bags often have no serial number at all; Bonnie Cashin designed for Coach from 1962 to '
                                '1974.',
                                '1970s–1980s: numbers made only of digits, unique to each bag.',
                                'From 1994: a letter, one or two digits, a letter, a dash and four digits. The first letter is '
                                'the month (A = January, skipping I), the digit is the year, the second letter is the factory '
                                'and the last four digits are the style — so K8P-9870 is a Court bag (style 9870) from October '
                                '1998.',
                                'Later 1990s and 2000s creeds name other countries — Costa Rica, Puerto Rico, Italy and then '
                                'Asia — as production moved overseas.',
                                '2014–2016: many creeds were left blank, with the style number on a small white fabric tag in '
                                'a seam or pocket.',
                                'An F at the start of the style number usually means the bag was made for Coach Outlet, which '
                                'sells for less than full-price lines.'],
                    'table': []},
                   {'h2': 'Where to sell a Coach bag',
                    'paras': ['Where you sell depends on the bag. Vintage leather finds collectors on eBay; current styles '
                              'like the Tabby move quickly on Poshmark and Mercari; higher-value bags such as the Rogue can be '
                              'worth consigning.'],
                    'bullets': ['eBay: the widest audience and the best place to research sold prices; strong for vintage '
                                'Coach and rarer colors.',
                                'Poshmark and Mercari: easy listing and plenty of Coach shoppers, especially for current and '
                                'casual styles.',
                                'Vestiaire Collective and other consignment sites: worth considering for higher-priced bags, '
                                'in exchange for a larger fee.',
                                'Facebook Marketplace: local cash sales with no shipping, best for lower-value bags.',
                                'Coach (Re)Loved: trade an eligible bag in at a Coach store for Coach credit, not cash. Outlet '
                                'bags are not accepted.'],
                    'table': []}]),
    dict(slug="le-creuset-dutch-oven", name="Le Creuset Dutch Oven", cat="Home",
         intro="Le Creuset enameled Dutch ovens hold value exceptionally well. Discontinued colors and larger sizes can approach retail prices secondhand.",
         conditions=[("Excellent / rare color", "$180–$250"), ("Good", "$110–$160"), ("Chipped enamel", "$70–$95")],
         factors=["Size (5.5qt and 7.25qt are popular)", "Discontinued colors (Flame, rare limited tones)", "Interior enamel chips", "Knob type (phenolic vs. metal)", "Lid fit and cracks"],
         platforms=["eBay", "Facebook Marketplace", "Poshmark", "Mercari"],
         faqs=[("Which Le Creuset colors are worth the most?", "Discontinued and limited-edition colors command premiums. Classic Flame and rare regional colors are especially sought after."),
               ("Does a chipped Dutch oven still sell?", "Yes, at a discount. Minor exterior chips matter less than interior enamel damage, which affects cooking.")]),
    dict(slug="vintage-pyrex-bowls", name="Vintage Pyrex Bowls", cat="Home",
         intro="Vintage Pyrex is a collector favorite. Rare patterns and complete nesting sets can sell for surprising sums, while common pieces move steadily.",
         conditions=[("Rare pattern / complete set", "$70–$120"), ("Good common pattern", "$30–$55"), ("Faded / worn", "$18–$28")],
         factors=["Pattern rarity (promotional patterns spike)", "Complete nesting sets vs. singles", "Print fading and dishwasher wear", "Chips and cracks", "Original lids for casseroles"],
         platforms=["eBay", "Etsy", "Facebook Marketplace", "Mercari"],
         faqs=[("Which Pyrex patterns are most valuable?", "Rare promotional patterns like Lucky in Love, Pink Gooseberry, and Atomic Eyes command the highest prices; common patterns still sell well as sets."),
               ("How does fading affect Pyrex value?", "Bright, un-faded prints sell for significantly more. Dishwasher-dulled pieces drop in value but still have a market.")]),
    dict(slug="stanley-quencher-tumbler", name="Stanley Quencher Tumbler", cat="Home",
         intro="The Stanley Quencher's viral demand created a lively resale market, with limited and collaboration colors reselling above retail.",
         conditions=[("Limited color / new", "$45–$60"), ("Good used", "$28–$40"), ("Scratched", "$20–$26")],
         factors=["Limited-edition and collab colors", "New vs. used", "Lid and straw included", "Scratches and dishwasher dulling", "Season/hype cycles"],
         platforms=["Mercari", "eBay", "Poshmark", "Facebook Marketplace"],
         faqs=[("Why do some Stanley cups resell above retail?", "Limited drops and collaborations (e.g. holiday and brand partnerships) sell out fast, pushing secondhand prices above the original price."),
               ("Do used Stanley tumblers sell?", "Yes, at a discount — especially popular or discontinued colors, provided the lid and straw are included.")]),
    dict(slug="ralph-lauren-polo-sweater", name="Ralph Lauren Polo Sweater", cat="Clothing",
         intro="Polo Ralph Lauren knitwear is a thrift-flip favorite. Cable-knits, quarter-zips, and bold vintage logos drive the strongest resale.",
         conditions=[("Vintage / excellent", "$50–$70"), ("Good", "$30–$45"), ("Worn", "$20–$28")],
         factors=["Vintage logo era", "Material (lambswool/cotton cable-knit)", "Pilling and moth holes", "Size", "Bold or rare colorways"],
         platforms=["Depop", "eBay", "Poshmark", "Grailed"],
         faqs=[("Are vintage Polo sweaters worth more?", "Older pieces with distinctive logos and quality knits generally resell higher than current basics."),
               ("Do moth holes ruin resale value?", "Small holes drop value but don't kill it — disclose them clearly with photos and price accordingly.")]),
    dict(slug="birkenstock-arizona-sandals", name="Birkenstock Arizona Sandals", cat="Shoes",
         intro="Birkenstock Arizonas resell steadily thanks to durability and consistent demand. Suede, shearling-lined, and limited colors do best.",
         conditions=[("Like new", "$55–$70"), ("Good", "$35–$48"), ("Worn footbed", "$25–$32")],
         factors=["Material (suede/leather/shearling)", "Footbed wear and imprint", "Cork condition", "Size", "Limited or discontinued colors"],
         platforms=["Poshmark", "eBay", "Depop", "Mercari"],
         faqs=[("Do worn Birkenstocks sell?", "Yes, at a discount. A molded footbed reduces value but many buyers seek broken-in pairs; cork and strap condition matter most."),
               ("Which Birkenstock styles resell best?", "Arizona and Boston in suede or shearling-lined versions, plus limited colors, tend to hold value best.")]),
    dict(slug="ray-ban-wayfarer-sunglasses", name="Ray-Ban Wayfarer Sunglasses", cat="Accessories",
         intro="Ray-Ban Wayfarers have durable resale demand. Authenticity and lens condition drive most of the price on the secondhand market.",
         conditions=[("Excellent / with case", "$70–$90"), ("Good", "$45–$60"), ("Scratched lenses", "$30–$40")],
         factors=["Authenticity (etched logo, engravings)", "Lens scratches", "Original case and cloth", "Frame color/style", "Prescription vs. original lenses"],
         platforms=["eBay", "Poshmark", "Mercari", "Vestiaire"],
         faqs=[("How do I authenticate Ray-Bans?", "Look for the etched 'RB' on the left lens, engraved logo on the arm, and consistent branding. Photos of these details raise buyer trust."),
               ("Do scratched sunglasses still sell?", "Yes, at a lower price. Replacement lenses are available, so scratched frames retain some value.")]),
    dict(slug="kitchenaid-stand-mixer", name="KitchenAid Stand Mixer", cat="Home",
         intro="KitchenAid stand mixers hold value strongly and sell quickly locally. Working condition, color, and included attachments drive the price.",
         conditions=[("Excellent / extra attachments", "$220–$300"), ("Good working", "$150–$200"), ("Cosmetic wear", "$120–$145")],
         factors=["Working motor and gears", "Included attachments (bowl, whisk, dough hook, extras)", "Color (popular and discontinued colors)", "Cosmetic scratches", "Bowl-lift vs. tilt-head model"],
         platforms=["Facebook Marketplace", "eBay", "Craigslist", "OfferUp"],
         faqs=[("Are KitchenAid mixers worth reselling?", "Yes — they hold value exceptionally well and sell fast locally, especially working models with attachments."),
               ("Does color affect KitchenAid resale value?", "Popular and discontinued colors can add value; unusual limited colors sometimes sell above common ones.")]),
    dict(slug="vintage-band-t-shirt", name="Vintage Band T-Shirt", cat="Clothing",
         intro="Vintage band tees are one of the most variable — and lucrative — resale categories. Era, band, and tour dates can swing value from tens to hundreds.",
         conditions=[("Rare band / true vintage", "$120–$200"), ("Good vintage", "$50–$90"), ("Newer / reprint", "$25–$40")],
         factors=["Band and tour rarity", "Era (single-stitch, tag brand like Brockum/Giant)", "Fades, holes, and 'thrashed' appeal", "Size (larger sells higher)", "Original vs. reprint"],
         platforms=["Depop", "eBay", "Etsy", "Grailed"],
         faqs=[("How do I know if a band tee is truly vintage?", "Single-stitch hems, tag brands like Brockum, Giant, or Anvil, and a soft, worn feel indicate true vintage. Reprints use modern double-stitch and tags."),
               ("Which band tees sell for the most?", "Rare metal, rap, and grunge tour tees from the '80s–'90s command the highest prices, especially in larger sizes.")]),
    dict(slug='nike-dunk-low', name='Nike Dunk Low', cat='Shoes',
         intro="The Nike Dunk Low is everywhere on the resale market. General releases like the 'Panda' now trade below retail, so condition, box and colorway decide what a pair brings.",
         conditions=[('Deadstock / unworn', '$65–$95'), ('Good', '$45–$60'), ('Worn / creased', '$25–$40')],
         factors=['Colorway (general releases vs. limited and SB pairs)', 'Deadstock vs. worn', 'Toe-box creasing and heel drag', 'Original box with matching label', "Size (common men's sizes sell fastest)"],
         platforms=['StockX', 'GOAT', 'eBay', 'Mercari'],
         faqs=[('Are Panda Dunks still worth anything?', "Yes, but less than retail for most sizes. The black-and-white 'Panda' was restocked so often that deadstock pairs usually sell under the $115 retail price, and worn pairs sell for less."), ('How do I show my Dunks are authentic?', 'Photograph the size tag inside the shoe and the box label; the style code on both should match. Clear shots of the stitching, Swoosh and insole help buyers trust the pair.')]),
    dict(slug='air-jordan-1', name='Air Jordan 1', cat='Shoes',
         intro='The Air Jordan 1 has the deepest resale market of any sneaker, but prices split sharply: limited and collaboration pairs sell for many times retail, while most general-release Highs now trade near or below it.',
         conditions=[('Deadstock / unworn', '$100–$160'), ('Good', '$65–$95'), ('Worn', '$40–$60')],
         factors=['High, Mid or Low (Retro High OG pairs are worth the most, Mids the least)', "Colorway and whether it's a limited release", 'Deadstock vs. worn', 'Creasing, sole wear and heel drag', 'Original box and extra laces'],
         platforms=['StockX', 'GOAT', 'eBay', 'Grailed'],
         faqs=[('Why are some Jordan 1s worth so much more?', 'Release size. Retro High OG pairs retail at $180, and widely produced colorways often resell below that, while limited pairs and collaborations like Off-White or Travis Scott can sell for thousands.'), ('How do I tell a real Jordan 1 from a fake?', 'Check the Wings logo on the collar, the stitching, the shape of the toe box and the size tag. Photos of the size tag and box label help buyers trust the pair, and fakes are common.')]),
    dict(slug='new-balance-550', name='New Balance 550', cat='Shoes',
         intro='The New Balance 550, a 1989 basketball shoe revived in 2020, is a steady secondhand seller. Clean white leather pairs move quickly, and collaborations bring the most.',
         conditions=[('Deadstock / unworn', '$80–$110'), ('Good', '$45–$70'), ('Worn', '$25–$40')],
         factors=['Colorway and collaborations (Aimé Leon Dore pairs lead)', 'Deadstock vs. worn', 'Yellowing or scuffing on the white leather and sole', 'Creasing across the toe', 'Size and original box'],
         platforms=['StockX', 'eBay', 'GOAT', 'Depop'],
         faqs=[('Which New Balance 550s are worth the most?', 'Collaborations, especially Aimé Leon Dore, sell for well above general releases. Most standard colorways trade close to the roughly $120 retail price new and lower once worn.'), ('Do worn 550s still sell?', 'Yes, if the leather is clean. Wipe down the uppers and midsole before photographing, and show any creasing or yellowing honestly.')]),
    dict(slug='adidas-samba', name='Adidas Samba', cat='Shoes',
         intro='The Adidas Samba, first made as an indoor football shoe, became one of the biggest sneaker trends of recent years. The Samba OG with its gum sole is the version resale buyers look for.',
         conditions=[('Deadstock / unworn', '$75–$100'), ('Good', '$45–$65'), ('Worn', '$25–$40')],
         factors=['Samba OG vs. other Samba versions', 'Colorway (classic black or white with gum sole, plus limited colors)', 'Collaborations (Wales Bonner pairs sell highest)', 'Suede T-toe and leather condition', 'Gum sole wear and discoloration'],
         platforms=['Depop', 'StockX', 'eBay', 'Poshmark'],
         faqs=[('Is the Samba OG worth more than other Sambas?', 'Usually yes. The Samba OG, with its suede T-toe overlay and gum sole, is the model the trend is about, so it outsells versions like the Samba Classic or ADV.'), ('How do I tell a real Samba OG?', "Check the gold 'Samba' lettering on the side, clean stitching on the three stripes and T-toe, and the size tag inside the tongue. Clear photos of these details build buyer trust.")]),
    dict(slug='ugg-classic-boots', name='UGG Classic Boots', cat='Shoes',
         intro='UGG Classic boots sell secondhand every winter. The Classic Mini and Ultra Mini are the most wanted, and clean sheepskin with little matting holds value best.',
         conditions=[('Like new', '$70–$100'), ('Good', '$40–$60'), ('Worn / stained', '$20–$35')],
         factors=['Style (Ultra Mini and Mini lead, then Short and Tall)', 'Water or salt stains on the suede', 'Matting of the sheepskin lining', 'Heel wear and collapsed shape', 'Season (demand is highest in fall and winter)'],
         platforms=['Poshmark', 'eBay', 'Mercari', 'Depop'],
         faqs=[('How do I prove my UGGs are authentic?', 'Photograph the security label inside the boot (newer pairs have a QR code you can scan), the heel logo and the sheepskin lining. Fakes often use synthetic fleece instead of real twin-face sheepskin.'), ('Can I clean UGGs before selling?', "Yes. Brushing the suede and treating water spots with a suede cleaner can lift the price, but don't machine-wash them, which can shrink and stiffen the sheepskin.")]),
    dict(slug='arcteryx-beta-jacket', name="Arc'teryx Beta Jacket", cat='Clothing',
         intro="Arc'teryx Beta shells hold their value better than almost any rain jacket. Gore-Tex construction and cult status keep demand steady, and the Beta AR sells for noticeably more than the lighter Beta LT.",
         conditions=[('Like new', '$300–$400'), ('Good', '$200–$280'), ('Worn', '$120–$180')],
         factors=['Exact model (Beta AR sells above Beta LT and the base Beta)', 'Membrane condition (delamination or peeling seam tape kills value)', 'Colorway (black and current seasonal colors move fastest)', 'Size (M and L sell quickest)', 'Interior labels and care tag present'],
         platforms=['eBay', 'Grailed', 'Poshmark', 'Facebook Marketplace'],
         faqs=[("How do I tell a real Arc'teryx Beta from a fake?", "Look at the embroidered bird logo for clean, precise stitching, check that the care tag's font and spacing match genuine tags, and make sure the seam tape inside is complete. Smooth, solid-feeling zippers are another good sign."), ('Is a Beta jacket with peeling seam tape still sellable?', "Yes, but at a steep discount. Buyers treat delamination bubbles and peeling tape as the end of the shell's waterproofing, so price it as a worn piece and show the damage clearly in photos.")]),
    dict(slug='canada-goose-parka', name='Canada Goose Parka', cat='Clothing',
         intro="A Canada Goose parka is one of the highest-value outerwear pieces on the resale market. Iconic models like the Langford, Wyndham and Expedition sell for hundreds even when worn, as long as buyers can trust they're authentic.",
         conditions=[('Like new', '$550–$750'), ('Good', '$400–$530'), ('Worn', '$250–$380')],
         factors=["Model (Langford and Wyndham lead, then Expedition and women's Shelburne)", 'Authenticity proof (hologram label, Arctic disc patch, style number)', 'Down loft and any leaks or tears', 'Hood trim condition', 'Season (demand climbs as winter approaches)'],
         platforms=['eBay', 'Poshmark', 'The RealReal', 'Grailed'],
         faqs=[('How can I tell if a Canada Goose parka is real?', 'Parkas made since Fall 2017 carry a hologram label showing a polar bear. Also check the Arctic disc patch for crisp, even stitching, and find the style number at the top of the white care label. No single tell is enough on its own.'), ('Do parkas with real fur trim sell differently?', 'Canada Goose stopped making products with fur at the end of 2022, so older coyote-trimmed parkas are no longer made. Some buyers seek them out and others avoid fur, so list the trim type clearly.')]),
    dict(slug='barbour-waxed-jacket', name='Barbour Waxed Jacket', cat='Clothing',
         intro='Barbour waxed cotton jackets like the Bedale and Beaufort are built to be rewaxed and repaired for decades, which keeps secondhand demand strong. Well-kept classics and older made-in-England pieces sell best.',
         conditions=[('Like new / rewaxed', '$150–$220'), ('Good', '$90–$140'), ('Worn / needs rewax', '$50–$85')],
         factors=['Model (Bedale and Beaufort are the most searched)', 'Wax condition and whether it has been rewaxed', 'Tears, snags and corduroy collar wear', 'Color (olive and classic sage sell fastest)', 'Accurate chest size (Barbour labels use C-sizes in inches)'],
         platforms=['eBay', 'Poshmark', 'Grailed', 'Depop'],
         faqs=[('Should I rewax a Barbour before selling it?', 'It often helps. A dry, patchy jacket reads as neglected, while a freshly rewaxed one looks cared for. Barbour sells wax and offers a reproofing service, and either can lift the price of a tired jacket.'), ('How do I tell how old my Barbour is?', "The label is the best clue. The number of Royal Warrants printed on it changed over the years and helps date the jacket, and older classic models show 'Made in England' on the label.")]),
    dict(slug='patagonia-synchilla-snap-t', name='Patagonia Synchilla Snap-T', cat='Clothing',
         intro='The Patagonia Synchilla Snap-T is a fleece classic, and vintage made-in-USA pieces in bold 90s colors and prints are collector favorites that sell well above modern ones.',
         conditions=[('Vintage / made in USA', '$75–$140'), ('Good modern pullover', '$45–$70'), ('Worn / pilled', '$25–$40')],
         factors=['Made in USA vs. later production', 'Colorway and print (bold 90s colors and Aztec-style prints lead)', 'Pilling and fleece texture', 'Snaps and nylon placket condition', 'Size (M and L sell fastest)'],
         platforms=['eBay', 'Depop', 'Grailed', 'Poshmark'],
         faqs=[('How do I tell if my Snap-T is vintage?', "Check the interior tag for 'Made in USA' and look at the woven Patagonia label. Older pullovers often come in bold colors or prints that Patagonia no longer makes, which is what collectors search for."), ('Is a pilled Snap-T still worth selling?', 'Yes. Modern Snap-Ts still resell on brand demand, but pilling lowers the price. Rare vintage colors and prints sell on looks and can hold value even with some wear.')]),
    dict(slug='champion-reverse-weave-hoodie', name='Champion Reverse Weave Hoodie', cat='Clothing',
         intro="Champion's Reverse Weave is a heavyweight sweatshirt fabric cut against the grain to resist shrinking. Modern hoodies resell modestly, but vintage pieces with older labels or college graphics can sell for many times more.",
         conditions=[('Vintage / made in USA', '$60–$120'), ('Good modern hoodie', '$22–$35'), ('Worn / faded', '$12–$20')],
         factors=['Label era (older label styles bring a premium)', 'Made in USA vs. later imports', 'College or institution graphics', 'Side gusset panels and heavyweight fabric', 'Fading, stains and cuff wear'],
         platforms=['eBay', 'Depop', 'Grailed', 'Etsy'],
         faqs=[('How do I date a vintage Champion Reverse Weave?', "The label is the clue. Blue bar labels point to the 1960s–70s, white labels with the red and blue C logo to the late 70s and 80s, and red bar labels to the early 90s through the mid-2000s. A 'Made in USA' tag adds value."), ("How do I know it's real Reverse Weave?", "Look for a separate side panel, or gusset, sewn into each side seam from hem to armhole. It's a hallmark of Reverse Weave construction that ordinary Champion sweatshirts and imitations usually lack.")]),
    dict(slug='louis-vuitton-neverfull', name='Louis Vuitton Neverfull', cat='Bags',
         intro="The Louis Vuitton Neverfull is one of the most traded luxury bags on the resale market. It holds its value well, but only once a buyer is convinced it's authentic, so proof matters as much as condition.",
         conditions=[('Excellent / like new', '$1,550–$1,950'), ('Good', '$1,150–$1,500'), ('Worn / darkened trim', '$750–$1,100')],
         factors=['Authenticity: a date code on bags made before about March 2021, an embedded microchip after', 'Size (the MM is the most in demand; PM and GM sell for less)', 'Canvas (Monogram, Damier Ebène or Damier Azur)', 'Vachetta leather trim: even honey patina vs. water spots, cracks or frayed handles', 'Whether the zip pouch, dust bag and receipt are included'],
         platforms=['The RealReal', 'Vestiaire', 'eBay', 'Poshmark'],
         faqs=[('Where is the date code on a Neverfull, and does it prove the bag is real?', "On Neverfulls made before about March 2021 it's stamped on a small leather tab inside the bag — two letters for the workshop and four digits for the week and year (SD2119 is week 21 of 2019). Counterfeiters copy codes too, so a valid code is one check among many, not proof on its own."), ('My Neverfull has no date code. Is it fake?', "Not necessarily. Since about March 2021 Louis Vuitton has embedded an NFC microchip in the lining instead of stamping a date code. There's no public app that authenticates a bag from its chip, so buyers lean on construction details, receipts or an authentication service — and on eBay, handbags over $500 go through its Authenticity Guarantee.")]),
    dict(slug='michael-kors-handbag', name='Michael Kors Handbag', cat='Bags',
         intro='Michael Kors handbags are everywhere on the secondhand market, which keeps prices modest. Clean leather styles in neutral colors sell steadily; worn coated-canvas bags are a harder sell.',
         conditions=[('Like new', '$60–$95'), ('Good', '$35–$55'), ('Worn', '$18–$30')],
         factors=['Leather (such as Saffiano) vs. coated signature canvas', 'Popular styles like the Jet Set, Selma and Hamilton', 'Corner and handle wear', 'Hardware plating and engraved logo condition', 'Neutral colors (black, brown, tan) sell fastest'],
         platforms=['Poshmark', 'Mercari', 'eBay', 'Facebook Marketplace'],
         faqs=[('Why do used Michael Kors bags sell for so little?', 'Supply is huge: the bags are widely sold through outlets and department stores, often on discount, so buyers have plenty to choose from. Condition and a popular style make the difference.'), ('How do I show a Michael Kors bag is authentic?', "Photograph the interior label, the engraved hardware and logo plate, the zipper pulls and the stitching. Clear detail shots answer buyers' questions before they ask.")]),
    dict(slug='kate-spade-handbag', name='Kate Spade Handbag', cat='Bags',
         intro='Kate Spade handbags are a steady mid-range resale category. Leather satchels and crossbodies in good shape sell reliably, while worn nylon totes go for little.',
         conditions=[('Like new', '$60–$95'), ('Good', '$30–$55'), ('Worn', '$15–$28')],
         factors=['Leather (often Saffiano) vs. nylon or fabric', 'Style and current demand', 'Corner scuffs and handle wear', 'Interior stains and lining condition', 'Whether the dust bag and tags are included'],
         platforms=['Poshmark', 'Mercari', 'eBay', 'Depop'],
         faqs=[('Are new-with-tags Kate Spade bags worth much more?', "Yes — unused bags with tags typically sell for roughly twice what a used one does, so keep tags on anything you haven't carried."), ('Do outlet Kate Spade bags resell for less?', 'Usually. Many Kate Spade outlet bags were made for outlet stores rather than marked down from full-price lines, and buyers tend to pay less for them.')]),
    dict(slug='vera-bradley-bag', name='Vera Bradley Bag', cat='Bags',
         intro='Vera Bradley bags resell mostly on pattern. Everyday current prints go cheaply, while sought-after retired patterns in clean condition attract collectors.',
         conditions=[('Retired pattern / like new', '$35–$60'), ('Good', '$18–$32'), ('Worn / faded', '$8–$15')],
         factors=['Pattern name (retired and collaboration prints sell best)', 'Fading, pilling and frayed piping', 'Stains and odors (quilted cotton absorbs them)', 'Style (larger totes and duffels hold more value)', 'Original tags'],
         platforms=['Poshmark', 'eBay', 'Mercari', 'Facebook Marketplace'],
         faqs=[('Which Vera Bradley bags are worth the most?', 'Bags in popular retired patterns, especially unused ones with tags, sell for the most. Name the pattern in your listing, because collectors search by it.'), ('Can I wash a Vera Bradley bag before selling?', 'Many quilted cotton pieces can be hand- or machine-washed gently and air-dried, but washing can fade colors. Check the care tag first and describe any fading honestly.')]),
    dict(slug='longchamp-le-pliage', name='Longchamp Le Pliage', cat='Bags',
         intro="The Longchamp Le Pliage is a foldable nylon tote with leather trim, designed in 1993. It's cheap to buy secondhand, so condition decides the price: clean corners and intact leather handles sell, worn ones sit.",
         conditions=[('Like new', '$70–$110'), ('Good', '$40–$65'), ('Worn / corner wear', '$20–$35')],
         factors=['Corner wear and holes (the most common flaw)', 'Leather handles and flap: peeling, cracking or darkening', 'Size (Large and Medium totes are most in demand)', 'Color (black and navy sell fastest)', 'Line (leather Le Pliage Cuir and limited editions sell for more)'],
         platforms=['Poshmark', 'eBay', 'Mercari', 'Depop'],
         faqs=[('How do I tell a real Le Pliage from a fake?', 'Look at the embossed horse-and-jockey logo on the leather flap, the engraved snap, the zipper and the stitching. Fakes often have flat embossing and light, stiff nylon, so close-up photos help buyers.'), ('Is a Le Pliage with worn corners still worth selling?', 'Yes, but price it low and photograph the corners. Buyers expect some wear on an everyday tote; hiding it leads to returns.')]),
    dict(slug='yeti-rambler-tumbler', name='YETI Rambler Tumbler', cat='Home',
         intro='The YETI Rambler is one of the most common insulated tumblers on resale sites. Everyday colors sell at a steep discount to retail, while limited and discontinued colors hold value far better.',
         conditions=[('New / limited color', '$25–$40'), ('Good used', '$14–$22'), ('Scratched / no lid', '$6–$12')],
         factors=['Limited-edition and discontinued colors', 'Size (10, 20 and 30 oz are the common Rambler tumblers)', 'Original MagSlider lid included', 'Scratches, dents and worn powder coat', 'Custom engraving or logos (company logos usually lower the price)'],
         platforms=['Mercari', 'eBay', 'Poshmark', 'Facebook Marketplace'],
         faqs=[('Are used YETI tumblers worth selling?', 'Yes, but expect a fraction of retail for common colors. Limited and retired colors with the lid included are where most of the resale value is.'), ('How do I spot a fake YETI Rambler?', "Counterfeits are common. Compare the logo, the markings on the bottom and the lid's fit and finish with a genuine one, and be wary of rare colors priced far below what they usually sell for.")]),
    dict(slug='vitamix-blender', name='Vitamix Blender', cat='Home',
         intro='Vitamix blenders are built to last, so used ones keep a solid resale market. A working motor, a clean container and the newer series drive the price.',
         conditions=[('Excellent / Ascent series', '$220–$300'), ('Good working (5200, 5300)', '$120–$180'), ('Cosmetic wear / cloudy container', '$70–$110')],
         factors=['Series (Ascent above Legacy models like the 5200, Legacy above Explorian)', 'Motor runs smoothly at every speed with no burning smell', 'Container clarity and blade condition', 'Tamper and extra containers included', 'Base scratches and cord condition'],
         platforms=['Facebook Marketplace', 'eBay', 'Mercari', 'Poshmark'],
         faqs=[("Does a cloudy container lower a Vitamix's value?", 'Yes. Cloudy or scratched containers are one of the first things buyers notice, and a clear container or a spare one helps the price.'), ('Does the Vitamix warranty transfer to a buyer?', 'Usually not, so a second owner has no warranty cover. A short video of the blender running at full speed reassures buyers.')]),
    dict(slug='corningware-blue-cornflower', name='CorningWare Blue Cornflower', cat='Home',
         intro='Blue Cornflower is the original CorningWare pattern, made from 1958 to 1987. Common casseroles sell modestly, while early pieces, rare shapes and complete sets with lids bring more.',
         conditions=[('Rare piece / complete set', '$60–$120'), ('Good casserole with lid', '$20–$40'), ('Faded / no lid', '$8–$15')],
         factors=['Early pieces (1958–1961 pieces have no P- model number)', 'Rare shapes like the P-108 percolator', 'Matching original lid', 'Decal fading and scratches', 'Chips and cracks'],
         platforms=['eBay', 'Etsy', 'Facebook Marketplace', 'Mercari'],
         faqs=[('How do I tell how old my Blue Cornflower dish is?', 'P- model numbers on the bottom were introduced in 1961, so pieces without one are usually from the first years. Early casseroles also have sloped sides, while later ones are straighter.'), ('Is all Blue Cornflower CorningWare valuable?', 'No. It was made for nearly three decades, so common casseroles sell for modest sums. Rare shapes, early pieces and full sets with lids are what collectors pay more for.')]),
    dict(slug='fiestaware-dishes', name='Fiestaware Dishes', cat='Home',
         intro='Fiesta dinnerware by Homer Laughlin has a large collector market. Vintage pieces in retired colors and serving pieces sell well, while post-1986 plates and cups are common.',
         conditions=[('Vintage rare color / serving piece', '$45–$90'), ('Vintage plate or bowl', '$12–$30'), ('Post-86 or worn piece', '$6–$12')],
         factors=['Vintage (1936–1972) or post-86 production', 'Retired colors like medium green and the original red', 'Serving pieces, pitchers and vases above plates and cups', 'Utensil marks, crazing and glaze chips', 'Backstamp (vintage marks have no letter date code)'],
         platforms=['eBay', 'Etsy', 'Facebook Marketplace', 'Mercari'],
         faqs=[('How do I tell vintage Fiesta from new?', "Vintage pieces often have an impressed lowercase 'fiesta' mark and no date code; post-86 backstamps carry a letter date code. Colors like medium green, forest green, gray and light green were only made in the vintage years."), ('Is old red Fiestaware safe to eat from?', 'The original red glaze contains uranium, and the EPA advises against using antique orange-red Fiestaware for food or drink. Collectors buy it for display.')]),
    dict(slug='all-clad-skillet', name='All-Clad Stainless Skillet', cat='Home',
         intro="All-Clad's bonded stainless skillets last for decades, so used ones sell steadily. Size, the line and how well the cooking surface cleans up decide the price.",
         conditions=[('Excellent / 12-inch or D5', '$65–$100'), ('Good 10-inch', '$40–$60'), ('Discolored / heavily scratched', '$20–$35')],
         factors=['Line (D3 tri-ply, D5 and Copper Core)', 'Size (10- and 12-inch skillets sell best)', 'Flat base with no warping', 'Discoloration and scratches on the cooking surface', 'Lid included'],
         platforms=['eBay', 'Facebook Marketplace', 'Mercari', 'Poshmark'],
         faqs=[('Does a stained All-Clad pan still sell?', 'Yes. Rainbow heat tint and browned spots on stainless usually clean off with a stainless cleaner such as Bar Keepers Friend, and a cleaned-up pan sells for noticeably more.'), ('How do I know which All-Clad line I have?', 'The line and size are usually stamped on the bottom of the pan. D3 and D5 stainless are bonded in Canonsburg, Pennsylvania, and buyers look for those names.')]),
]

# Guides on the site but not in the app's Daily Guess. tools/build_daily_guess.py
# turns every ITEMS row into rounds whose condition and "why" lines are
# String(localized:) in the app, so each needs an App.json entry in all five
# languages, and adding rows reshuffles the days the app plays. These went up
# in December 2026 for search; they join the app with their strings, in a
# release, by leaving this set.
WEB_ONLY = {
    "nike-dunk-low",
    "air-jordan-1",
    "new-balance-550",
    "adidas-samba",
    "ugg-classic-boots",
    "arcteryx-beta-jacket",
    "canada-goose-parka",
    "barbour-waxed-jacket",
    "patagonia-synchilla-snap-t",
    "champion-reverse-weave-hoodie",
    "louis-vuitton-neverfull",
    "michael-kors-handbag",
    "kate-spade-handbag",
    "vera-bradley-bag",
    "longchamp-le-pliage",
    "yeti-rambler-tumbler",
    "vitamix-blender",
    "corningware-blue-cornflower",
    "fiestaware-dishes",
    "all-clad-skillet",
}

# ── Grammar helpers (avoid "a The North Face" / "a ... Jeans") ───────────────
PLURAL = {"levis-501-vintage", "dr-martens-1460-boots", "lululemon-align-leggings",
          "birkenstock-arizona-sandals", "ray-ban-wayfarer-sunglasses", "vintage-pyrex-bowls",
          "fiestaware-dishes", "ugg-classic-boots"}

def condition_bounds(it):
    """Lowest and highest figure in the item's own condition table.

    The headline range and the table were two independent hand-written sets of
    numbers, and on 13 of the 16 items they disagreed: the table's worst tier
    sat below the headline "typical resale value", and below the figure the
    FAQ JSON-LD answer was built from. A reader who scrolled saw the page
    contradict itself, and so did anyone parsing the structured data.

    Deriving both from one source makes them unable to disagree again.
    """
    # Digits with their thousands commas, so "$1,550" is 1550 and not 1 and 550.
    figures = [int(n.replace(",", "")) for _, rng in it["conditions"]
               for n in re.findall(r"\d[\d,]*\d|\d", rng)]
    if not figures:
        # No fallback to a second set of numbers. A `low`/`high` pair on the
        # item was what this function exists to stop being consulted, and
        # keeping it as a fallback left a copy that could drift — which it
        # had, on 13 of 16 items. An item with no condition table cannot
        # publish a range at all, and should fail the build rather than
        # quietly publish a figure nothing else agrees with.
        raise ValueError(f"{it['slug']} has no condition table to derive a range from")
    return (min(figures), max(figures))


def usd(n): return f"${n:,}"                                                 # $1,550, as the tables write it
def is_plural(it): return it["slug"] in PLURAL
def base(name): return name[4:] if name.startswith("The ") else name          # drop leading "The "
def obj(it):                                                                  # object phrase w/ article
    b = base(it["name"]);  return b if is_plural(it) else f"a {b}"
def question(it):                                                             # sentence-case H1/FAQ
    b = base(it["name"])
    return f"How much are {b} worth to resell?" if is_plural(it) else f"How much is a {b} worth to resell?"
# `answer(it)` used to live here, building the one-sentence range prose that
# the FAQPage schema's synthesised first entry asserted. With that entry gone
# it had no caller, and nothing to be given: the same fact already reaches the
# reader three times, better written each time — the `<meta name="description">`
# ("… resale value is typically $40–$120 depending on condition"), the intro
# line under the h1, and the by-condition table. Kept as a note rather than as
# dead code, since an unused generator function is the kind of thing that gets
# wired back into a template by someone assuming it was meant to be there.

# ── Shared chrome ────────────────────────────────────────────────────────────
STYLE = """
@font-face{font-family:'Fraunces';font-style:normal;font-weight:100 900;font-display:swap;src:url('/fonts/fraunces-latin.woff2') format('woff2');}
@font-face{font-family:'Fraunces';font-style:italic;font-weight:100 900;font-display:swap;src:url('/fonts/fraunces-italic-latin.woff2') format('woff2');}
@font-face{font-family:'DM Sans';font-style:normal;font-weight:100 900;font-display:swap;src:url('/fonts/dmsans-latin.woff2') format('woff2');}
*,*::before,*::after{box-sizing:border-box;margin:0;padding:0;}
:root{color-scheme:light;accent-color:#A94E29;--bg:#FAF7F4;--card:#F3EDE8;--surface:#fff;/* --surface is read by build_guess.py, which appends to this STYLE */--band:#1C1410;--ink:#1C1410;--warm-gray:#6E625B;--text-muted:#726860;--terra-fill:#A94E29;--terra-text:#A94E29;--sage-text:#4F7355;--sage-dim:rgba(122,158,126,0.12);--border:#E8DDD7;}
/* Dark theme. Same palette as index.html, and the same split: --ink is text,
   --band is the deliberately dark CTA card, and the two used to be one token
   (--dark) which cannot serve both once the page can invert. --on-band and
   --terra-fill do not change: both describe white text on a surface that is
   dark in either theme. */
@media (prefers-color-scheme:dark){:root{color-scheme:dark;accent-color:#EC8A63;--bg:#1A1512;--card:#231D1A;--surface:#2A2320;--band:#0C0A08;--ink:#F6F1ED;--warm-gray:#ABA098;--text-muted:#A2978F;--terra-text:#EC8A63;--sage-text:#A3C9A8;--sage-dim:rgba(143,184,148,0.18);--border:#3A302A;}}
body{background:var(--bg);color:var(--ink);font-family:'DM Sans',sans-serif;font-size:17px;line-height:1.65;-webkit-font-smoothing:antialiased;}
a{color:var(--terra-text);}
/* ── Motion ─────────────────────────────────────────────────────────────────
   CSS-only on these pages, deliberately. They are SEO content: the homepage
   can justify an IntersectionObserver, but here an entrance animation that
   depends on JavaScript would risk hiding article text from a reader (or a
   crawler) if the script never runs. A pure keyframe with `both` fill always
   resolves to the visible state, so the worst case is that the text simply
   appears.
   Everything is disabled under prefers-reduced-motion. */
@media (prefers-reduced-motion: no-preference){
  @keyframes riseIn{from{opacity:.001;transform:translate3d(0,14px,0)}to{opacity:1;transform:none}}
  h1,.lede,.crumbs,table,h2,p,ul,.cta,.related,.price-card,.hero .find{animation:riseIn .5s cubic-bezier(.22,.61,.36,1) both}
  .crumbs{animation-delay:.02s} h1{animation-delay:.06s} .lede{animation-delay:.12s}
  table{animation-delay:.18s}
  .cta{animation-delay:.24s}
  a,.cta a{transition:transform .18s cubic-bezier(.22,.61,.36,1),opacity .18s ease}
  .cta a:hover{transform:translateY(-2px)}
  .related a:hover{transform:translateX(3px)}
}
@media (prefers-reduced-motion: reduce){
  *,*::before,*::after{animation-duration:.001ms!important;transition-duration:.001ms!important}
}
a:focus-visible,button:focus-visible,summary:focus-visible{outline:2px solid var(--terra-text);outline-offset:3px;border-radius:4px;}
/* --terra-fill, not --terracotta: white on the lighter brand tone is 3.39:1,
   and a selection nobody can read is worse than the default one. */
::selection{background:var(--terra-fill);color:#fff;}
/* Ranges and figures sit in aligned columns; proportional digits make the
   column ragged and shift it as the numbers change. */
.range,.val{font-variant-numeric:tabular-nums;}
h1,h2{text-wrap:balance;}
.lede{text-wrap:pretty;}
.wrap{max-width:760px;margin:0 auto;padding:0 20px;}
header.site{border-bottom:1px solid var(--border);background:color-mix(in srgb,var(--bg) 86%,transparent);position:sticky;top:0;z-index:50;-webkit-backdrop-filter:saturate(1.4) blur(14px);backdrop-filter:saturate(1.4) blur(14px);}
header.site .wrap{display:flex;align-items:center;justify-content:space-between;height:64px;}
.logo{display:inline-flex;align-items:center;gap:8px;font-family:'Fraunces',serif;font-weight:700;font-size:22px;color:var(--ink);text-decoration:none;}
.logo img{display:block;border-radius:22%;}
.nav-cta{background:var(--terra-fill);color:#fff;text-decoration:none;font-weight:600;font-size:14px;padding:9px 18px;border-radius:10px;}
main{padding:48px 0 24px;}
.crumbs{font-size:14px;color:var(--warm-gray);margin-bottom:20px;}
.crumbs a{color:var(--warm-gray);display:inline-block;padding:4px 0;}
h1{font-family:'Fraunces',serif;font-weight:600;font-size:40px;line-height:1.1;letter-spacing:-1px;color:var(--ink);margin-bottom:12px;}
h2{font-family:'Fraunces',serif;font-weight:600;font-size:26px;color:var(--ink);margin:36px 0 12px;}
p{margin-bottom:16px;}
.lede{font-size:19px;color:var(--ink);}
.hub-game{margin-top:10px;font-size:15px;color:var(--warm-gray);}
.hub-game a{color:var(--terra-text);font-weight:600;}
.range{display:inline-block;background:var(--sage-dim);color:var(--sage-text);font-weight:700;font-family:'Fraunces',serif;font-size:22px;padding:6px 16px;border-radius:12px;margin:6px 0 8px;}
/* Guide hero: the question, the answer and the next step, with the item's
   photo beside them where there is one. */
.hero{display:grid;gap:28px;align-items:center;margin-bottom:8px;}
.hero.has-photo{grid-template-columns:minmax(0,1.35fr) minmax(0,1fr);}
.hero:not(.has-photo) .price-card{max-width:480px;}
.hero .find{margin:0;}
.hero .find img{width:100%;max-height:none;aspect-ratio:4/5;object-fit:cover;box-shadow:0 18px 40px -18px rgba(28,20,16,.35);}
.price-card{background:var(--surface);border:1px solid var(--border);border-radius:20px;padding:20px 22px;margin-top:20px;box-shadow:0 1px 0 rgba(28,20,16,.03),0 14px 30px -20px rgba(28,20,16,.25);}
.pc-kicker{font-size:12.5px;font-weight:700;letter-spacing:.6px;text-transform:uppercase;color:var(--warm-gray);}
.price-card .range{display:block;background:none;padding:0;margin:4px 0 14px;font-size:40px;line-height:1.1;letter-spacing:-.5px;color:var(--sage-text);}
.price-card .quick-cta{margin:0;}
.price-card .quick-cta a{display:block;text-align:center;}
td .bar{display:inline-block;vertical-align:middle;width:72px;height:6px;border-radius:3px;background:var(--sage-dim);margin-right:12px;overflow:hidden;}
td .bar i{display:block;height:100%;border-radius:3px;background:var(--sage-text);opacity:.75;}
main ul li::marker{color:var(--terra-text);}
@media(max-width:700px){.hero.has-photo{grid-template-columns:1fr;}.hero .find img{aspect-ratio:3/2;}.price-card .range{font-size:34px;}td .bar{width:32px;margin-right:8px;}}
table{width:100%;border-collapse:collapse;margin:8px 0 4px;}
th,td{text-align:left;padding:12px 14px;border-bottom:1px solid var(--border);}
th{font-size:13px;text-transform:uppercase;letter-spacing:.5px;color:var(--warm-gray);}
td.val{font-weight:700;color:var(--sage-text);text-align:right;white-space:nowrap;}
ul{margin:0 0 16px 20px;}li{margin-bottom:6px;}
.cta{background:radial-gradient(120% 140% at 0% 0%,#3A2418 0%,var(--band) 55%);border-radius:24px;padding:32px 28px;margin:40px 0;text-align:center;box-shadow:0 24px 48px -28px rgba(28,20,16,.6);}
.cta h3{font-family:'Fraunces',serif;color:#fff;font-size:24px;font-weight:600;margin-bottom:8px;}
.cta p{color:#C0B6AB;margin-bottom:18px;}
.cta a{display:inline-block;background:var(--terra-fill);color:#fff;text-decoration:none;font-weight:700;padding:13px 26px;border-radius:12px;}
.related{background:var(--card);border:1px solid var(--border);border-radius:20px;padding:22px 24px;margin:28px 0;}
.related h2{font-size:20px;margin:0 0 10px;}
.related a{display:block;padding:6px 0;}
details{border-bottom:1px solid var(--border);padding:14px 0;}
summary{font-weight:600;cursor:pointer;color:var(--ink);}
details p{margin:10px 0 0;color:var(--text-muted);}
.quick-cta{margin:4px 0 8px;}
.quick-cta a{display:inline-block;background:var(--terra-fill);color:#fff;text-decoration:none;font-weight:700;font-size:16px;padding:11px 20px;border-radius:12px;}
.mbar,.mbar-space{display:none;}
@media(max-width:767px){
  .mbar-space{display:block;height:84px;}
  .mbar{display:flex;align-items:center;justify-content:space-between;gap:12px;position:fixed;left:12px;right:12px;bottom:12px;z-index:90;background:var(--band);border-radius:16px;padding:10px 10px 10px 16px;box-shadow:0 8px 28px rgba(0,0,0,.28);}
  .mbar-txt{display:flex;flex-direction:column;min-width:0;}
  .mbar-txt strong{font-family:'Fraunces',serif;font-size:15px;color:#FAF7F4;}
  .mbar-txt span{font-size:11.5px;color:rgba(250,247,244,.6);white-space:nowrap;}
  .mbar a{flex:0 0 auto;background:var(--terra-fill);color:#fff;text-decoration:none;font-weight:700;font-size:14px;padding:10px 16px;border-radius:11px;}
}
.find{margin:24px 0 8px;}
.find img{display:block;width:auto;max-width:100%;height:auto;max-height:420px;border-radius:16px;background:var(--card);}
.find figcaption{font-size:12px;color:var(--warm-gray);margin-top:6px;}
.find figcaption a{color:var(--warm-gray);}
footer.site{border-top:1px solid var(--border);margin-top:40px;padding:28px 0;font-size:14px;color:var(--warm-gray);}
footer.site .wrap{display:flex;flex-wrap:wrap;column-gap:18px;}
footer.site a{color:var(--warm-gray);display:inline-block;padding:6px 0;}
footer.site .wrap>div,footer.site .wrap>p{flex-basis:100%;}
.disclaimer{font-size:13px;color:var(--warm-gray);margin-top:24px;}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin:20px 0;}
.grid a{background:var(--card);border:1px solid var(--border);border-radius:14px;padding:16px 18px;text-decoration:none;color:var(--ink);font-weight:600;}
.grid a span{display:block;font-size:13px;color:var(--sage-text);font-weight:700;margin-top:4px;}
@media(max-width:600px){h1{font-size:32px;}.grid{grid-template-columns:1fr;}}
"""

# Titles for guides whose searchers don't use the page's own name, from
# Search Console's queries (16 months to 2026-12-23). Each keeps the range.
#   Coach: "coach resale value", "coach bag resale value", "coach purse ..."
#     (the most-searched item terms on the site); nobody typed "leather handbag".
#   Lululemon: "used lululemon align leggings" and "... used", together 40
#     impressions at positions 15-21.
#   Ray-Ban: "ray ban resale value", "how much are used ray bans worth".
#   Dr. Martens: 639 impressions and no click; searched as "doc martens
#     resale value".
SEARCH_TITLES = {
    "coach-leather-handbag": "Coach Bag Resale Value: {range} for a Used Coach Purse",
    "lululemon-align-leggings": "Used Lululemon Align Leggings: Resale Value {range}",
    "ray-ban-wayfarer-sunglasses": "Ray-Ban Wayfarer Resale Value: {range} Used",
    "dr-martens-1460-boots": "Doc Martens 1460 Resale Value: {range} Used",
}

# The same line as the homepage's sticky bar (index.html, `.mcta-txt`).
MOBILE_BAR_SUB = "Free · 1 scan a day · iPhone"

def header(ct):
    return (f'<header class="site"><div class="wrap">'
            f'<a class="logo" href="/"><img src="/favicon-192.png" width="28" height="28" alt="">SnapWorth</a>'
            f'<a class="nav-cta" href="{html.escape(app_store(ct))}">Get the app</a>'
            f'</div></header>')

def footer():
    return ('<footer class="site"><div class="wrap">'
            '<a href="/">Home</a><a href="/worth">Resale Values</a>'
            '<a href="/support">Support</a>'
            '<a href="https://api.snapworth.eu/privacy">Privacy</a>'
            '<div style="margin-top:12px">© ' + str(YEAR) + ' SnapWorth</div>'
            '</div></footer>')

def cta(name, ct):
    # Wording is deliberately a *range*, not an "exact value".
    #
    # This previously read "Know your exact value in seconds". The app does not
    # produce an exact value and never claims to: it returns a price range with
    # a confidence level, and support.html states plainly that estimates are "a
    # useful reference range, not a guaranteed sale price". The old headline
    # contradicted our own support page and promised more than the product
    # delivers — the same class of unsupported claim the App Store screenshot
    # review removed ("real sold listings").
    #
    # "Level", not "score": the app shows a band (High / Medium / Low), not a
    # number. cb92610 made that change on index.html and support.html and
    # missed this generator, so every /worth page kept saying "score".
    return (f'<div class="cta"><h3>Check your own item in seconds</h3>'
            f'<p>Typical ranges only go so far. Snap a photo of your {html.escape(name)} and SnapWorth\'s AI estimates a resale range for your item and its condition, with a confidence level.</p>'
            f'<a href="{html.escape(app_store(ct))}">Download SnapWorth — free</a></div>')

# A photo of the item on its guide: the openly licensed ones the app's Daily
# Guess uses (tools/daily_guess_photos.json holds the author and licence, and
# is read here so the credit cannot drift from the app's), resized into
# website/finds/ (width and height as served, so the page doesn't jump). Stanley's is left out: it shows a Stanley bottle, not a
# Quencher, and a guide must not picture the wrong product.
GUIDE_PHOTOS = {
    "nike-air-max-90": (640, 480, "A pair of white, grey and infrared-red Nike Air Max 90 sneakers in their box"),
    "coach-leather-handbag": (640, 480, "A grey-taupe Coach leather handbag with a top handle, on a chair"),
    "levis-501-vintage": (640, 853, "A pair of light-wash, ripped Levi's 501 jeans laid flat on a wooden floor"),
    "kitchenaid-stand-mixer": (640, 631, "A dark red KitchenAid Artisan stand mixer with a steel bowl"),
    "le-creuset-dutch-oven": (450, 318, "A red Le Creuset enamelled cast-iron casserole"),
    "birkenstock-arizona-sandals": (640, 426, "A worn pair of Birkenstock Arizona sandals on a wooden deck by the water"),
    "dr-martens-1460-boots": (500, 491, "A worn pair of black Dr. Martens 1460 boots"),
    "ralph-lauren-polo-sweater": (640, 716, "A brown Polo Ralph Lauren wool sweater with suede elbow patches"),
    "ray-ban-wayfarer-sunglasses": (640, 375, "A pair of black Ray-Ban Wayfarer sunglasses with green lenses"),
    "vintage-band-t-shirt": (600, 900, "A vintage pink \"The Welders\" punk band T-shirt"),
    "vintage-pyrex-bowls": (478, 450, "Vintage rose-patterned Pyrex bowls and a lidded casserole"),
}

def photo_html(item):
    import json
    slug = item["slug"]
    if slug not in GUIDE_PHOTOS:
        return ""
    credits = {c["slug"]: c for c in json.loads(
        (ROOT.parent / "tools/daily_guess_photos.json").read_text(encoding="utf-8"))}
    c = credits[slug]
    w, h, alt = GUIDE_PHOTOS[slug]
    e = html.escape
    lic = (f'<a href="{e(c["license_url"])}" target="_blank" rel="noopener license">{e(c["license"])}</a>'
           if c.get("license_url") else e(c["license"]))
    return (f'<figure class="find"><img src="/finds/{slug}.webp" width="{w}" height="{h}" loading="lazy" alt="{e(alt)}">'
            f'<figcaption>Photo: <a href="{e(c["file_page_url"])}" target="_blank" rel="noopener">{e(c["author"])}</a>, {lic}</figcaption></figure>\n')

def sections_html(item):
    """A guide's optional long-form sections, in English only.

    For a guide whose searches ask more than one range can answer: Coach's
    rank at 20-48 for "how much is my coach purse worth" and its variants,
    which want models, dating and where to sell. Each section is an h2 with
    paragraphs, then an optional list, then an optional table whose first row
    is its header. The translations don't carry them.
    """
    e = html.escape
    out = []
    for sec in item.get("sections", []):
        part = [f"<h2>{e(sec['h2'])}</h2>"]
        part += [f"<p>{e(para)}</p>" for para in sec.get("paras", [])]
        if sec.get("bullets"):
            part.append("<ul>" + "".join(f"<li>{e(b)}</li>" for b in sec["bullets"]) + "</ul>")
        if sec.get("table"):
            head, *body = sec["table"]
            part.append(f"<table><thead><tr><th>{e(head[0])}</th><th style=\"text-align:right\">{e(head[1])}</th></tr></thead><tbody>"
                        + "".join(f"<tr><td>{e(a)}</td><td class='val'>{e(b)}</td></tr>" for a, b in body)
                        + "</tbody></table>")
        out.append("\n".join(part))
    return "\n\n".join(out) + ("\n" if out else "")

def page_html(item, related):
    RANGE_LOW, RANGE_HIGH = condition_bounds(item)
    name = item["name"]; e = html.escape
    # No "({YEAR} Resale Value)" suffix. It cost 20 characters on titles that
    # already ran 66-77 — so every one of the 16 was over the ~60 SERPs show,
    # and the suffix was the part being cut. It was also a dated string in a
    # file nothing regenerates on a schedule (there is no website CI job), so
    # on 1 January every title would have read as a year out of date. The year
    # stays in the meta description and the H1, where truncation does not bite
    # and where it is worth having.
    #
    # The range is in the title now (2026-12). Search Console showed the guides
    # at an average position of 9.2 with 0.5% of impressions clicked: a result
    # that asks "How much is it worth?" and makes you click to find out loses
    # to one that answers in the link. The figure comes from the same
    # `condition_bounds` as the page, so the title cannot disagree with it. No
    # title passes 60 characters: " Resale" is added only where it fits.
    #
    # "Used" because that is the word the searches carry ("how much is a used
    # kitchenaid mixer worth", "used lululemon align leggings"); a "Vintage"
    # item already says it. A guide whose searchers name the item differently
    # from its page gets its own title in SEARCH_TITLES.
    rng = f"{usd(RANGE_LOW)}–{usd(RANGE_HIGH)}"
    if item["slug"] in SEARCH_TITLES:
        title = SEARCH_TITLES[item["slug"]].format(range=rng)
    else:
        verb = "Are" if is_plural(item) else "Is a"
        used = "" if base(name).startswith("Vintage") else "Used "
        title = f"How Much {verb} {used}{base(name)} Worth? {rng}"
        if len(title) + len(" Resale") <= 60:
            title += " Resale"
    # `condition_bounds`, like the headline and the JSON-LD answer. This still
    # formatted the dataset's own `low`/`high`, so the meta description a search
    # result shows disagreed with the page behind it on 13 of the 16 items.
    desc = (f"{name} resale value: {rng} used. Prices by condition, "
            f"what raises them, where it sells best, and a free photo check for yours.")
    url = f"{SITE}/worth/{item['slug']}"
    ct = f"worth_{item['slug']}"

    rows = build_worth_i18n.tier_rows(item["conditions"])
    factors = "".join(f"<li>{e(f)}</li>" for f in item["factors"])
    # A marketplace with a fee page links to it (#228): the guide answers
    # "what is it worth", the fee page "what do I keep".
    fee_pages = {v["name"]: k for k, v in build_fees.PUBLISHED.items()}
    fee_links = " · ".join(f'<a href="/fees/{k}" style="display:inline">{e(v["name"])} fees</a>'
                           for k, v in build_fees.PUBLISHED.items())
    plats = "".join(
        f'<li><a href="/fees/{fee_pages[p]}">{e(p)}</a> — see what {e(p)} takes from a sale</li>'
        if p in fee_pages else f"<li>{e(p)}</li>" for p in item["platforms"])
    # One list, used by both the visible accordion and the FAQPage schema.
    #
    # The schema was built as `[(question(item), answer(item))] + item["faqs"]`
    # while the accordion iterated `item["faqs"]` alone, so the synthesised
    # pair was declared as an on-page FAQ with its answer nowhere in the
    # rendered body — the string occurred exactly once per page, inside the
    # ld+json block. Google's requirement for FAQPage is that the full question
    # and answer be visible on the source page, so that entry was markup
    # asserting something the page did not say, on all sixteen pages.
    #
    # Dropped from the schema rather than added to the page. Rendering it was
    # tried first and the output settled it: `question(item)` is the *same
    # string* as the `<h1>`, so every page gained an accordion row repeating
    # its own title, and the range it answers with is already on the page twice
    # — in the intro line and in the by-condition table. FAQPage also earns no
    # rich result for a site like this (see the note below), so there is
    # nothing to weigh against the noise.
    all_faqs = list(item["faqs"])
    faqs_html = "".join(
        f"<details><summary>{e(q)}</summary><p>{e(a)}</p></details>" for q, a in all_faqs)
    related_html = "".join(
        f'<a href="/worth/{r["slug"]}">{e(r["name"])} '
        f'<span>{usd(condition_bounds(r)[0])}–{usd(condition_bounds(r)[1])}</span></a>'
        for r in related)

    # FAQPage plus BreadcrumbList, emitted as one @graph.
    #
    # FAQPage alone earns nothing: Google restricted FAQ rich results to
    # government and health sites in August 2023, so the only structured data
    # on the site was the one kind that cannot produce a rich result. The
    # breadcrumb trail below was rendering as a plain <div> of text and ›
    # characters, which is exactly the markup BreadcrumbList exists to
    # describe — and that one *does* still show in results.
    ld = {
        "@context": "https://schema.org",
        "@graph": [
            {
                "@type": "FAQPage",
                "mainEntity": [
                    {"@type": "Question", "name": q,
                     "acceptedAnswer": {"@type": "Answer", "text": a}}
                    for q, a in all_faqs
                ],
            },
            {
                "@type": "BreadcrumbList",
                "itemListElement": [
                    {"@type": "ListItem", "position": 1, "name": "Home",
                     "item": f"{SITE}/"},
                    {"@type": "ListItem", "position": 2, "name": "Resale Values",
                     "item": f"{SITE}/worth"},
                    {"@type": "ListItem", "position": 3, "name": name, "item": url},
                ],
            },
        ],
    }
    import json
    faq_json = json.dumps(ld, ensure_ascii=False)

    return f"""<!doctype html><html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
{SMART_BANNER}<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<link rel="canonical" href="{url}">
{build_worth_i18n.alternates(f"/worth/{item['slug']}")}<meta property="og:type" content="article"><meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}"><meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}/og-image.png">
<meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(title)}"><meta name="twitter:description" content="{e(desc)}">
<meta name="twitter:image" content="{SITE}/og-image.png">
<link rel="icon" href="/favicon-32.png" sizes="32x32">
<style>{STYLE}</style>
<script type="application/ld+json">{faq_json}</script>
</head><body>
{header(ct)}
<main><div class="wrap">
<nav class="crumbs" aria-label="Breadcrumb"><a href="/">Home</a> › <a href="/worth">Resale Values</a> › {e(name)}</nav>
{build_worth_i18n.hero(f"<h1>{e(question(item))}</h1><p class='lede'>{e(item['intro'])}</p>" + build_worth_i18n.price_card("Resale value by condition", rng, ct, "Check yours free with a photo"), photo_html(item))}

<h2>{e(name)} resale value by condition</h2>
<table><thead><tr><th>Condition</th><th style="text-align:right">Typical resale</th></tr></thead>
<tbody>{rows}</tbody></table>
<p class="disclaimer">Ranges reflect typical US secondhand prices and are a guide, not an appraisal. Actual value varies by demand, timing, and platform fees.</p>

<h2>What affects the resale value of {e(obj(item))}</h2>
<ul>{factors}</ul>

<h2>Best places to sell {e(obj(item))}</h2>
<ul>{plats}</ul>
{sections_html(item)}
{cta(base(name), ct)}

<h2>Frequently asked questions</h2>
{faqs_html}

<div class="related"><h2>Check other items</h2>{related_html}
<a href="/guess">Guess the price: test your eye on ten real items</a>
<p style="margin:10px 0 0;font-size:15px">What marketplaces take: {fee_links}</p>
<a href="/worth" style="color:var(--terra-text);font-weight:700;margin-top:8px">See all resale values →</a></div>
{build_worth_i18n.switcher(f"/worth/{item['slug']}", "en")}
</div></main>
{footer()}
{build_worth_i18n.mobile_bar(ct, "Get the app", MOBILE_BAR_SUB)}
{ANALYTICS}</body></html>"""

def hub_html():
    e = html.escape
    cats = {}
    for it in ITEMS:
        cats.setdefault(it["cat"], []).append(it)
    blocks = ""
    for cat in sorted(cats):
        cards = "".join(
            f'<a href="/worth/{it["slug"]}">{e(it["name"])}'
            f'<span>{usd(condition_bounds(it)[0])}–{usd(condition_bounds(it)[1])}</span></a>'
            for it in cats[cat])
        blocks += f"<h2>{e(cat)}</h2><div class='grid'>{cards}</div>"
    title = f"What Is It Worth? {len(ITEMS)} Free Resale Value Guides"
    desc = ("Typical secondhand prices for Levi's, Nike, Coach, Le Creuset, Pyrex and more, "
            "by condition, with what affects value and where to sell. Free, no sign-up.")
    # The hub had no structured data at all. An ItemList describes what it
    # actually is — an index of 16 guides — and the BreadcrumbList matches the
    # trail rendered below it.
    import json
    hub_ld = json.dumps({
        "@context": "https://schema.org",
        "@graph": [
            {
                "@type": "BreadcrumbList",
                "itemListElement": [
                    {"@type": "ListItem", "position": 1, "name": "Home",
                     "item": f"{SITE}/"},
                    {"@type": "ListItem", "position": 2, "name": "Resale Values",
                     "item": f"{SITE}/worth"},
                ],
            },
            {
                "@type": "ItemList",
                "name": "Resale value guides",
                "numberOfItems": len(ITEMS),
                "itemListElement": [
                    {"@type": "ListItem", "position": n, "name": it["name"],
                     "url": f"{SITE}/worth/{it['slug']}"}
                    for n, it in enumerate(ITEMS, start=1)
                ],
            },
        ],
    }, ensure_ascii=False)

    return f"""<!doctype html><html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
{SMART_BANNER}<title>{e(title)}</title><meta name="description" content="{e(desc)}">
<link rel="canonical" href="{SITE}/worth">
{build_worth_i18n.alternates("/worth")}<meta property="og:type" content="website"><meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}"><meta property="og:url" content="{SITE}/worth">
<meta property="og:image" content="{SITE}/og-image.png">
<meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(title)}"><meta name="twitter:description" content="{e(desc)}">
<meta name="twitter:image" content="{SITE}/og-image.png">
<link rel="icon" href="/favicon-32.png" sizes="32x32">
<style>{STYLE}</style>
<script type="application/ld+json">{hub_ld}</script></head><body>
{header('worth_hub')}
<main><div class="wrap">
<nav class="crumbs" aria-label="Breadcrumb"><a href="/">Home</a> › Resale Values</nav>
<h1>What are your thrift finds worth?</h1>
<p class="lede">Typical secondhand resale values for popular items, plus what drives the price and where to sell. Want a range for your own item and its condition? Snap a photo with SnapWorth.</p>
<p class="hub-game">Or find out how good your eye already is &mdash; <a href="/guess">guess the price on ten of these</a>.</p>
{blocks}
{cta('thrift find', 'worth_hub')}
{build_worth_i18n.switcher("/worth", "en")}
</div></main>
{footer()}
{build_worth_i18n.mobile_bar('worth_hub', "Get the app", MOBILE_BAR_SUB)}
{ANALYTICS}</body></html>"""

def llms_full():
    """/llms-full.txt: every guide's figures and facts as plain text.

    /llms.txt (hand-written) says what SnapWorth is; this is the dataset behind
    the guides, for an assistant answering "what is a used X worth" that would
    rather read a list than parse 36 pages. Generated from ITEMS like the pages,
    so it cannot disagree with them, and with no App Store link: it is a
    reference, and the campaign table has one llms row, on llms.txt.
    """
    out = [
        "# SnapWorth resale value guides: full data",
        "",
        "> Typical US secondhand resale prices for popular thrift and resale items, by condition,",
        "> with what moves the price and where each sells. From the guides at https://www.snapworth.eu/worth.",
        "> These are typical ranges for guidance, not appraisals and not live sold-listing data.",
        "> SnapWorth itself (the iPhone app that estimates a resale range from a photo) is described in",
        "> https://www.snapworth.eu/llms.txt.",
        "",
    ]
    for it in sorted(ITEMS, key=lambda i: (i["cat"], i["name"])):
        lo, hi = condition_bounds(it)
        out += [f"## {it['name']}", "",
                f"- Guide: {SITE}/worth/{it['slug']}",
                f"- Category: {it['cat']}",
                f"- Typical resale value: {usd(lo)}–{usd(hi)}, depending on condition",
                "- By condition: " + "; ".join(f"{c} {v}" for c, v in it["conditions"]),
                "- What affects the price: " + "; ".join(it["factors"]),
                "- Where it sells: " + ", ".join(it["platforms"]),
                "", it["intro"], ""]
        for q, a in it["faqs"]:
            out += [f"Q: {q}", f"A: {a}", ""]
    return "\n".join(out).rstrip() + "\n"

def _git(*args: str) -> str:
    return subprocess.run(["git", *args], cwd=ROOT.parent, capture_output=True,
                          text=True, check=True).stdout.strip()


def lastmod(path: pathlib.Path) -> str:
    """The date the file behind a URL last changed, from git.

    A file with uncommitted changes is stamped today: it is about to be
    committed, and this is the run that sees it. A clean file carries its last
    commit's author date. Author, not committer, date, because a rebase or an
    amend rewrites the committer date without changing the page.

    That makes the sitemap a function of the committed history, so CI can
    regenerate it and fail when it is stale, the same as the pages.
    Committing on a later day than the run that stamped "today" leaves one
    URL a day behind; CI says so, and running this again fixes it.

    Merge commits are skipped. When both sides of a merge changed a page, the
    merge is not TREESAME to either parent, so plain `git log -1` names the
    merge itself, dated the day it was merged rather than any day the page was
    edited. If both sides had stamped the same day, their sitemap lines agree
    and merge cleanly, so a "Merge pull request" commit on main, or the
    synthetic merge a pull_request run checks out, would fail CI with no content
    change. Without merges the page keeps the date of its newest edit. Sides
    that stamped different days conflict on that sitemap line instead:
    resolve it, commit the merge, then run this. Run mid-merge, it sees the
    page staged and stamps today, which the committed merge never reproduces.

    The previous stamp was the file's mtime, which is not in git. A checkout
    sets every mtime to the checkout time, so the committed sitemap kept
    whatever day someone last ran this, 2026-09-12 for all 20 URLs while
    index.html changed on the 20th and the 25th.
    """
    rel = str(path.relative_to(ROOT.parent))
    try:
        if _git("status", "--porcelain", "--", rel):
            return TODAY
        return _git("log", "-1", "--no-merges", "--format=%as", "--", rel) or TODAY
    except (OSError, subprocess.CalledProcessError):
        # No git at all: an mtime is still better than one date for every URL.
        return datetime.date.fromtimestamp(path.stat().st_mtime).isoformat()


def build():
    # A shallow clone knows one commit, so every file's "last change" would be
    # that commit and every URL would get its date. Refuse rather than write it.
    try:
        shallow = _git("rev-parse", "--is-shallow-repository") == "true"
    except (OSError, subprocess.CalledProcessError):
        shallow = False
    if shallow:
        sys.exit("sitemap lastmod needs the full git history; this clone is "
                 "shallow (in Actions: actions/checkout with fetch-depth: 0)")

    # individual pages
    for i, item in enumerate(ITEMS):
        related = [ITEMS[(i + k) % len(ITEMS)] for k in (1, 2, 3, 4)]
        (OUT / f"{item['slug']}.html").write_text(page_html(item, related), encoding="utf-8")
    # hub
    (OUT / "index.html").write_text(hub_html(), encoding="utf-8")
    (ROOT / "llms-full.txt").write_text(llms_full(), encoding="utf-8")
    # sitemap
    # `lastmod` per URL, from git: see `lastmod`.
    #
    # Every entry used to carry `date.today()` from whenever the generator last
    # ran — so all 19 URLs claimed 2026-08-22 while index.html had changed on
    # 09-05 and support.html on 08-31. Google ignores lastmod entirely once it
    # is demonstrably inconsistent with the content, which makes a uniform
    # stamp worse than none: it spends the signal without carrying information.
    pages = [(f"{SITE}/", ROOT / "index.html"),
             (f"{SITE}/worth", OUT / "index.html"),
             (f"{SITE}/guess", ROOT / "guess.html"),
             (f"{SITE}/support", ROOT / "support.html")]
    pages += [(f"{SITE}/worth/{it['slug']}", OUT / f"{it['slug']}.html") for it in ITEMS]
    # The fee pages (#228), written before the sitemap so each has a lastmod.
    pages += build_fees.build(STYLE, header, footer, ANALYTICS, SMART_BANNER)
    # The guides in German, Spanish and Romanian: same figures, translated words.
    pages += build_worth_i18n.build(ITEMS, condition_bounds, STYLE, ANALYTICS, SMART_BANNER, YEAR)
    sm = ['<?xml version="1.0" encoding="UTF-8"?>',
          '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for u, path in pages:
        sm.append(f"  <url><loc>{u}</loc><lastmod>{lastmod(path)}</lastmod></url>")
    sm.append("</urlset>")
    (ROOT / "sitemap.xml").write_text("\n".join(sm) + "\n", encoding="utf-8")
    # robots
    (ROOT / "robots.txt").write_text(
        f"User-agent: *\nAllow: /\nSitemap: {SITE}/sitemap.xml\n", encoding="utf-8")
    print(f"Built {len(ITEMS)} pages + hub + {len(build_fees.PUBLISHED)} fee pages + "
          f"{len(build_worth_i18n.LANGS)} translations of the guides and hub + "
          f"sitemap ({len(pages)} urls) + robots.txt -> {OUT}")

if __name__ == "__main__":
    try:
        build()
    except MissingProviderToken as missing:
        # Before any page is written: the first link it builds raises.
        sys.exit(str(missing))
