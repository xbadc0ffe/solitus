import Foundation

/// One SF Symbol the icon picker offers, with the words that find it.
nonisolated struct SymbolChoice: Hashable, Sendable, Identifiable {
    /// The SF Symbol name.
    let name: String
    /// Words a search matches, lower case: what the symbol shows and the
    /// habits it suits ("run running jog cardio").
    let keywords: [String]

    var id: String { name }

    /// What VoiceOver reads: the symbol's name with spaces, "figure run".
    var spokenName: String {
        name.replacingOccurrences(of: ".", with: " ")
    }
}

/// A titled group of symbols in the picker.
nonisolated struct SymbolSection: Hashable, Sendable, Identifiable {
    let title: String
    let symbols: [SymbolChoice]

    var id: String { title }
}

/// The SF Symbols offered by the icon picker (DESIGN.md 7.4), in sections,
/// each with search keywords.
///
/// Every name must exist on the deployment target, iOS 26.4. A symbol
/// missing there draws nothing, so `SymbolCatalogTests` resolves each name
/// and checks the release it came in against the system's own table.
/// Each symbol appears once; its keywords carry the other places it could
/// have gone ("flame" is under Marks, and "calories" and "cook" find it).
nonisolated enum SymbolCatalog {
    static let sections: [SymbolSection] = [
        section("Health", [
            ("pills", "pills pill medication medicine meds tablets vitamins supplements drugs"),
            ("pill", "pill capsule medication medicine vitamin supplement"),
            ("cross.case", "first aid kit medical medicine health doctor"),
            ("cross.vial", "vial blood test lab sample"),
            ("syringe", "injection shot vaccine insulin needle jab"),
            ("bandage", "plaster bandaid wound first aid"),
            ("stethoscope", "doctor checkup appointment physician gp"),
            ("medical.thermometer", "temperature fever thermometer"),
            ("heart", "heart love health cardio"),
            ("waveform.path.ecg", "heart rate pulse ecg cardio"),
            ("blood.pressure.cuff", "blood pressure bp measure"),
            ("lungs", "lungs breathe breathing breath inhaler asthma"),
            ("eye", "eye eyes vision sight drops"),
            ("eyeglasses", "glasses spectacles vision reading"),
            ("ear", "ear ears hearing"),
            ("mouth", "mouth teeth tooth brush floss dental smile lips"),
            ("allergens", "allergy allergies pollen hay fever"),
            ("facemask", "mask face"),
            ("microbe", "germs virus bacteria illness"),
            ("staroflife", "emergency medical ambulance"),
            ("scalemass", "weight weigh scale body"),
            ("heart.text.clipboard", "health record notes symptoms log"),
            ("figure.stand", "posture stand standing body"),
            ("hands.and.sparkles", "wash hands hygiene clean soap"),
            ("comb", "hair comb groom brush"),
            ("mustache", "shave shaving beard moustache"),
            ("eyedropper", "drops eye drops skincare dropper serum"),
            ("shower", "shower wash bathe hygiene"),
            ("bathtub", "bath bathtub soak relax"),
        ]),
        section("Fitness", [
            ("figure.walk", "walk walking steps stroll"),
            ("figure.run", "run running jog jogging runner cardio"),
            ("figure.hiking", "hike hiking trail walk outdoors"),
            ("figure.walk.treadmill", "treadmill walk walking gym"),
            ("figure.run.treadmill", "treadmill run running gym cardio"),
            ("dumbbell", "weights gym lifting workout exercise strength"),
            ("figure.strengthtraining.traditional", "weights lifting strength gym barbell"),
            ("figure.strengthtraining.functional", "strength training kettlebell functional gym"),
            ("figure.core.training", "core abs situps crunches plank workout"),
            ("figure.cross.training", "crossfit cross training workout"),
            ("figure.highintensity.intervaltraining", "hiit intervals workout cardio"),
            ("figure.mixed.cardio", "cardio workout exercise"),
            ("figure.yoga", "yoga stretch pose"),
            ("figure.pilates", "pilates core"),
            ("figure.flexibility", "stretch stretching flexibility mobility"),
            ("figure.cooldown", "cool down stretch recovery"),
            ("figure.barre", "barre ballet"),
            ("figure.dance", "dance dancing"),
            ("figure.pool.swim", "swim swimming pool laps"),
            ("figure.open.water.swim", "swim swimming open water sea lake"),
            ("figure.water.fitness", "aqua aerobics water fitness"),
            ("bicycle", "bike bicycle cycling cycle ride"),
            ("figure.outdoor.cycle", "cycling bike ride outdoor"),
            ("figure.indoor.cycle", "spin spinning cycling bike indoor"),
            ("figure.elliptical", "elliptical cross trainer"),
            ("figure.indoor.rowing", "rowing rower erg row"),
            ("figure.stair.stepper", "stair stepper stairs"),
            ("figure.stairs", "stairs climb steps"),
            ("figure.step.training", "step aerobics"),
            ("figure.jumprope", "skipping jump rope"),
            ("figure.boxing", "boxing punch"),
            ("figure.kickboxing", "kickboxing martial arts kick"),
            ("figure.climbing", "climbing bouldering climb"),
            ("figure.roll", "wheelchair roll push"),
            ("figure.hand.cycling", "handbike hand cycling"),
            ("stopwatch", "stopwatch timer time workout laps"),
            ("trophy", "trophy win award goal prize"),
            ("medal", "medal award achievement winner"),
        ]),
        section("Sports", [
            ("sportscourt", "court sport game"),
            ("figure.tennis", "tennis"),
            ("tennis.racket", "tennis racket"),
            ("tennisball", "tennis ball"),
            ("figure.table.tennis", "ping pong table tennis"),
            ("figure.badminton", "badminton shuttlecock"),
            ("figure.pickleball", "pickleball paddle"),
            ("figure.squash", "squash"),
            ("figure.golf", "golf"),
            ("figure.basketball", "basketball hoops"),
            ("basketball", "basketball ball"),
            ("figure.outdoor.soccer", "football soccer"),
            ("soccerball", "football soccer ball"),
            ("american.football", "american football"),
            ("figure.volleyball", "volleyball"),
            ("volleyball", "volleyball ball"),
            ("baseball", "baseball"),
            ("figure.bowling", "bowling"),
            ("figure.archery", "archery bow"),
            ("figure.skiing.downhill", "skiing ski slopes"),
            ("figure.skiing.crosscountry", "cross country skiing"),
            ("figure.snowboarding", "snowboard snowboarding"),
            ("figure.surfing", "surf surfing"),
            ("figure.skateboarding", "skate skateboard skateboarding"),
            ("figure.ice.skating", "ice skating skate"),
            ("figure.equestrian.sports", "horse riding equestrian"),
            ("figure.sailing", "sailing sail"),
            ("figure.fishing", "fishing fish angling"),
            ("figure.gymnastics", "gymnastics"),
            ("flag.pattern.checkered", "finish race goal checkered"),
        ]),
        section("Mind and mood", [
            ("brain.head.profile", "brain mind mental think head therapy"),
            ("brain", "brain mind think learn"),
            ("figure.mind.and.body", "meditate meditation mindfulness yoga calm"),
            ("apple.meditate", "meditate meditation breathe mindfulness calm"),
            ("figure.taichi", "tai chi qigong calm"),
            ("wind", "breathe breathing calm air wind"),
            ("face.smiling", "mood smile happy feeling feelings"),
            ("sparkles", "gratitude positive joy magic sparkle"),
            ("hands.clap", "celebrate applause gratitude praise"),
            ("hand.thumbsup", "good positive like win"),
            ("theatermasks", "mood feelings theatre theater drama acting"),
            ("quote.bubble", "affirmation quote mantra"),
            ("bubble.left.and.bubble.right", "talk conversation therapy chat"),
            ("lightbulb", "idea think inspiration lights"),
        ]),
        section("Sleep and rest", [
            ("bed.double", "sleep bed rest nap bedtime"),
            ("moon.zzz", "sleep night bedtime zzz"),
            ("powersleep", "sleep nap rest"),
            ("zzz", "sleep snooze nap zzz"),
            ("moon", "night evening bedtime moon"),
            ("moon.stars", "night stars bedtime"),
            ("alarm", "alarm wake up morning early"),
            ("sunrise", "morning wake up early sunrise dawn"),
            ("sunset", "evening sunset wind down dusk"),
            ("sun.max", "sun day morning sunlight daylight sunscreen"),
            ("sofa", "relax rest couch sofa"),
            ("chair.lounge", "relax rest lounge"),
            ("beach.umbrella", "holiday vacation relax beach break"),
        ]),
        section("Food and drink", [
            ("fork.knife", "eat meal food lunch dinner breakfast"),
            ("cup.and.saucer", "coffee tea cafe caffeine cup"),
            ("mug", "coffee tea mug hot drink"),
            ("cup.and.heat.waves", "tea hot drink warm"),
            ("wineglass", "wine alcohol drink drinks"),
            ("waterbottle", "water bottle hydrate hydration drink"),
            ("drop", "water drink hydrate hydration drop"),
            ("takeoutbag.and.cup.and.straw", "takeaway takeout fast food junk soda"),
            ("carrot", "vegetables veg veggies healthy eating carrot"),
            ("fish", "fish seafood omega aquarium"),
            ("birthday.cake", "cake sugar sweets dessert birthday"),
            ("popcorn", "snacks snack popcorn movie"),
            ("frying.pan", "cook cooking fry"),
            ("cooktop", "cook cooking stove hob"),
            ("oven", "bake baking oven roast"),
            ("microwave", "microwave meal heat"),
            ("refrigerator", "fridge food groceries"),
            ("basket", "groceries shopping basket"),
        ]),
        section("Cut back", [
            ("nosign", "no stop avoid quit ban never"),
            ("xmark.octagon", "stop quit no"),
            ("hand.raised", "stop resist urge pause boundary"),
            ("smoke", "smoking smoke cigarette cigarettes vape tobacco"),
            ("exclamationmark.triangle", "warning caution careful"),
            ("iphone.slash", "phone screen time no phone"),
            ("bell.slash", "notifications quiet mute silence"),
            ("speaker.slash", "quiet noise mute silence"),
            ("eye.slash", "look away hide"),
            ("cart.badge.minus", "spending less shopping buy"),
            ("tv.slash", "no tv television screen time"),
        ]),
        section("Home and chores", [
            ("house", "home house chores"),
            ("washer", "laundry washing clothes wash"),
            ("dryer", "laundry dry drying clothes"),
            ("dishwasher", "dishes dishwasher"),
            ("sink", "sink dishes wash"),
            ("bubbles.and.sparkles", "clean cleaning wash tidy scrub"),
            ("trash", "trash rubbish bin garbage"),
            ("arrow.3.trianglepath", "recycle recycling"),
            ("tshirt", "clothes laundry outfit tshirt"),
            ("hanger", "clothes ironing wardrobe hang"),
            ("lamp.table", "lamp light"),
            ("lightswitch.on", "lights switch power"),
            ("key", "keys key lock door"),
            ("door.left.hand.open", "door leave go out"),
            ("toilet", "toilet bathroom"),
            ("spigot", "tap water garden hose"),
            ("hammer", "repair fix diy hammer"),
            ("wrench.and.screwdriver", "repair maintenance tools fix"),
            ("screwdriver", "fix diy screwdriver"),
            ("paint.bucket.classic", "decorate paint painting diy"),
            ("robotic.vacuum", "vacuum hoover clean floors"),
            ("scissors", "cut craft haircut scissors"),
            ("shippingbox", "packages post parcel box delivery"),
            ("archivebox", "archive declutter storage box"),
            ("cabinet", "cupboard storage drawers"),
            ("fan", "fan air cool"),
            ("powerplug", "charge plug electricity"),
        ]),
        section("Learning and hobbies", [
            ("book", "read reading book"),
            ("book.closed", "read book diary"),
            ("books.vertical", "books library reading"),
            ("text.book.closed", "textbook study"),
            ("graduationcap", "study school university class course exam"),
            ("character.book.closed", "language dictionary vocabulary words"),
            ("translate", "language translate learn languages"),
            ("pencil", "write writing journal notes"),
            ("pencil.and.scribble", "journal draw sketch write"),
            ("highlighter", "study highlight revise"),
            ("note.text", "notes note"),
            ("music.note", "music song practice"),
            ("pianokeys", "piano keyboard music practice"),
            ("guitars", "guitar music practice"),
            ("music.mic", "sing singing karaoke voice"),
            ("headphones", "listen podcast music audio"),
            ("paintbrush", "paint painting art brush"),
            ("paintpalette", "art colours colors paint"),
            ("camera", "photo photography camera"),
            ("photo", "photos pictures photo"),
            ("film", "film movie watch cinema"),
            ("puzzlepiece", "puzzle game jigsaw"),
            ("dice", "dice board games game"),
            ("keyboard", "typing keyboard"),
            ("chevron.left.forwardslash.chevron.right", "code coding programming developer"),
            ("terminal", "terminal code shell"),
            ("function", "maths math formula"),
            ("newspaper", "news read paper"),
            ("magazine", "magazine read"),
            ("mic", "podcast record voice microphone"),
            ("binoculars", "birdwatching explore look"),
            ("ruler", "measure ruler draw"),
        ]),
        section("Work and admin", [
            ("briefcase", "work job office"),
            ("envelope", "email mail letter inbox"),
            ("tray", "inbox tray"),
            ("folder", "files folder"),
            ("doc.text", "document doc paperwork"),
            ("paperclip", "attach paperwork"),
            ("printer", "print printer"),
            ("signature", "sign signature"),
            ("checklist", "checklist todo list tasks"),
            ("list.bullet", "list todo"),
            ("list.clipboard", "checklist clipboard plan"),
            ("square.and.pencil", "write edit notes compose"),
            ("chart.bar", "chart progress stats"),
            ("chart.line.uptrend.xyaxis", "growth progress chart investing"),
            ("chart.pie", "pie chart budget share"),
            ("target", "goal target aim focus"),
            ("flag", "goal flag milestone"),
            ("bell", "reminder notification bell"),
            ("phone", "call phone ring"),
            ("video", "video call meeting"),
            ("building.2", "office building work"),
            ("externaldrive", "backup drive storage"),
            ("arrow.triangle.2.circlepath", "sync update refresh"),
            ("magnifyingglass", "search find look"),
            ("pin", "pin important"),
            ("paperplane", "send message email"),
            ("lanyardcard", "badge work id pass"),
        ]),
        section("Money", [
            ("dollarsign.circle", "money dollar finance budget cash"),
            ("dollarsign", "money dollar"),
            ("eurosign.circle", "euro money"),
            ("sterlingsign.circle", "pound sterling money"),
            ("yensign.circle", "yen money"),
            ("indianrupeesign.circle", "rupee money"),
            ("bitcoinsign.circle", "crypto bitcoin"),
            ("creditcard", "card spend spending pay payment"),
            ("banknote", "cash money notes bills"),
            ("wallet.pass", "wallet pass ticket"),
            ("cart", "shopping groceries buy cart"),
            ("bag", "shopping bag"),
            ("giftcard", "gift card voucher"),
            ("gift", "gift present birthday"),
            ("tag", "price tag sale label"),
            ("building.columns", "bank banking"),
            ("percent", "percent interest savings rate"),
            ("storefront", "shop store"),
            ("dollarsign.arrow.circlepath", "refund subscription recurring payment"),
        ]),
        section("People", [
            ("person", "person me self"),
            ("person.2", "friends people meet social"),
            ("person.3", "group team family"),
            ("figure.2.and.child.holdinghands", "family kids children"),
            ("figure.and.child.holdinghands", "parent child kids"),
            ("figure.child", "child kid"),
            ("stroller", "baby stroller pram pushchair"),
            ("teddybear", "kids toy child teddy"),
            ("message", "message text chat"),
            ("hand.wave", "hello greet wave"),
            ("figure.wave", "wave hello greet"),
            ("party.popper", "party celebrate celebration"),
            ("balloon", "party birthday balloon"),
        ]),
        section("Nature and pets", [
            ("leaf", "plants nature green eco garden vegan leaf"),
            ("tree", "tree nature outdoors park"),
            ("camera.macro", "flower plant garden"),
            ("mountain.2", "mountain hike outdoors"),
            ("cloud", "cloud weather"),
            ("cloud.rain", "rain weather umbrella"),
            ("snowflake", "snow winter cold ice"),
            ("thermometer.snowflake", "cold shower ice bath plunge"),
            ("water.waves", "sea swim water waves beach"),
            ("globe.europe.africa", "world earth planet"),
            ("pawprint", "pet pets animal dog cat walk"),
            ("dog", "dog walk pet puppy"),
            ("cat", "cat pet kitten"),
            ("bird", "bird birds birdwatching"),
            ("tortoise", "tortoise turtle slow"),
            ("hare", "rabbit bunny fast"),
            ("lizard", "reptile lizard"),
            ("ladybug", "bug insect garden"),
            ("ant", "ant insect"),
        ]),
        section("Travel", [
            ("car", "car drive driving"),
            ("bus", "bus commute"),
            ("tram", "tram commute"),
            ("train.side.front.car", "train commute rail"),
            ("airplane", "flight fly travel trip plane"),
            ("sailboat", "sailing boat"),
            ("ferry", "ferry boat"),
            ("scooter", "scooter"),
            ("motorcycle", "motorbike motorcycle"),
            ("fuelpump", "fuel petrol gas"),
            ("ev.charger", "charge electric car"),
            ("suitcase", "travel packing luggage holiday"),
            ("figure.walk.suitcase.rolling", "travel luggage trip airport"),
            ("map", "map explore navigate"),
            ("location", "location place"),
            ("mappin", "place pin"),
            ("signpost.right", "direction route way"),
            ("tent", "camping camp tent outdoors"),
            ("globe.americas", "world travel globe"),
        ]),
        section("Devices", [
            ("iphone", "phone screen time mobile"),
            ("ipad", "tablet ipad"),
            ("laptopcomputer", "laptop computer work"),
            ("desktopcomputer", "computer desktop"),
            ("display", "screen monitor display"),
            ("applewatch", "watch smartwatch"),
            ("tv", "tv television watch screen"),
            ("gamecontroller", "games gaming console play video games"),
            ("battery.100percent", "charge battery"),
            ("wifi", "internet wifi online"),
            ("antenna.radiowaves.left.and.right", "radio podcast broadcast"),
        ]),
        section("Time", [
            ("clock", "time clock hour"),
            ("timer", "timer countdown"),
            ("hourglass", "hourglass time wait patience"),
            ("calendar", "calendar date schedule day plan"),
            ("calendar.badge.clock", "appointment schedule"),
            ("deskclock", "clock desk"),
            ("clock.arrow.circlepath", "history routine habit again"),
            ("repeat", "repeat routine habit loop again"),
        ]),
        section("Marks", [
            ("circle", "circle dot plain"),
            ("checkmark.circle", "done check complete tick"),
            ("checkmark.seal", "verified done badge"),
            ("star", "star favourite favorite"),
            ("bolt", "energy power lightning electric charge"),
            ("flame", "fire streak hot calories burn cook spicy"),
            ("sparkle", "sparkle shine"),
            ("bookmark", "bookmark save"),
            ("crown", "crown king queen best"),
            ("diamond", "diamond gem"),
            ("square", "square"),
            ("triangle", "triangle"),
            ("hexagon", "hexagon"),
            ("seal", "seal badge"),
            ("shield", "shield protect safety"),
            ("infinity", "infinity forever"),
            ("number", "number count"),
            ("questionmark.circle", "question"),
            ("exclamationmark.circle", "important attention"),
            ("plus.circle", "add more plus"),
            ("minus.circle", "less reduce minus"),
            ("xmark.circle", "cross no"),
            ("rosette", "award ribbon achievement"),
            ("laurel.leading", "laurel award"),
        ]),
    ]

    /// Every symbol, in section order.
    static let all: [SymbolChoice] = sections.flatMap(\.symbols)

    /// The symbols a search finds, best first: those with a word that is
    /// the query word, then those with a word that starts with it, then
    /// those found through a related word (`IconSearch.related`). Every word
    /// of the query must match. Empty for an empty query.
    static func search(_ query: String) -> [SymbolChoice] {
        let words = IconSearch.words(in: query)
        guard !words.isEmpty else { return [] }
        let scored = indexed.compactMap { entry -> (choice: SymbolChoice, rank: IconSearch.Rank, order: Int)? in
            guard let rank = IconSearch.rank(words, against: entry.terms) else { return nil }
            return (entry.choice, rank, entry.order)
        }
        let sorted = scored.sorted { a, b in
            a.rank != b.rank ? a.rank < b.rank : a.order < b.order
        }
        return sorted.map(\.choice)
    }

    /// Each symbol with every word that finds it: its keywords, the parts
    /// of its name and the words of its section's title.
    private static let indexed: [(choice: SymbolChoice, terms: Set<String>, order: Int)] = {
        var result: [(SymbolChoice, Set<String>, Int)] = []
        var order = 0
        for section in sections {
            let sectionWords = IconSearch.words(in: section.title)
            for choice in section.symbols {
                var terms = Set(choice.keywords)
                terms.formUnion(IconSearch.words(in: choice.name.replacingOccurrences(of: ".", with: " ")))
                terms.formUnion(sectionWords)
                result.append((choice, terms, order))
                order += 1
            }
        }
        return result
    }()

    private static func section(_ title: String, _ items: [(name: String, keywords: String)]) -> SymbolSection {
        SymbolSection(
            title: title,
            symbols: items.map { SymbolChoice(name: $0.name, keywords: IconSearch.words(in: $0.keywords)) }
        )
    }
}
