import Foundation
import PhotoReading

/// What counts as what. The built-in model was asked for this first, and called a kitten a kind of dog: on 480 photos,
/// 70% of what it found that way was right, against 91% with a fixed list.
///
/// Each line starts with words that mean the same, then kinds of it. A kind can have a line of its own, so asking
/// for animals finds puppies, and asking for puppies doesn't find animals.
enum WishWords {
    /// The way a word on the list is written. It has them all in lowercase.
    static func label(_ word: String) -> String {
        switch word {
        case "christmas", "halloween", "easter", "thanksgiving", "hanukkah", "diwali", "eid", "lunar new year": word.capitalized
        default: word
        }
    }

    private static let list = """
        animal, creature: pet, farm animal, wild animal, bird, fish, insect
        wild animal, wildlife: bird, elephant, giraffe, zebra, lion, tiger, bear, monkey, deer, fox, wolf, squirrel, rabbit, kangaroo, camel, hippo, rhino, turtle, tortoise, frog, snake, lizard, dolphin, whale, seal, shark, crab
        pet: dog, cat, rabbit, hamster, guinea pig, goldfish, parrot
        farm animal, livestock: cow, horse, sheep, goat, pig, chicken, donkey, llama, alpaca
        dog, doggo, pooch: puppy, pup, poodle, labrador, retriever, terrier, bulldog, corgi, dachshund, beagle, husky, collie, sheepdog, shepherd dog, hound, chihuahua, pug, spaniel
        cat, kitty: kitten, tabby
        kitten
        puppy, pup
        horse: pony, foal, horseback, horse riding, horseback riding
        cow, cattle: bull, calf, calves, ox, oxen, highland cow
        sheep: lamb
        pig: piglet, hog
        chicken, hen: rooster, chick
        bird: duck, goose, geese, swan, seagull, gull, pigeon, dove, owl, eagle, hawk, parrot, penguin, flamingo, peacock, pelican, heron, crow, robin, hummingbird, sparrow, turkey, ostrich, chicken, rooster, puffin, toucan, songbird
        duck: duckling, mallard
        goose, geese: gosling
        bear: polar bear, grizzly, panda, bear cub
        teddy bear, stuffed animal, stuffed toy, plush toy, soft toy: teddy, stuffed bear, plush
        monkey: ape, gorilla, chimpanzee, orangutan, baboon
        deer: elk, moose, reindeer, fawn, stag, antelope
        fish: goldfish, koi, trout, salmon, shark
        insect, bug: butterfly, bee, moth, dragonfly, beetle, ladybug, ant, spider, caterpillar
        butterfly: moth
        aquarium: fish tank
        people, person, human, someone, anyone, folks: man, woman, child, teenager, crowd, couple, family, player, performer, bride, groom, friend, group of people, skier, surfer, snowboarder, skateboarder, cyclist, hiker, climber, runner, swimmer
        man, guy, gentleman: groom, boy
        woman, lady: bride, girl
        child, kid, kiddo, youngster, little one: boy, girl, baby, toddler, schoolchildren
        boy
        girl
        baby, newborn, infant: toddler
        family, relatives: people
        friend, buddy: people
        couple: bride and groom, two people
        teenager, teen
        portrait, headshot
        selfie
        crowd, audience: spectators
        beach, seaside, seashore, shore: sandy beach, shoreline
        ocean, sea: wave, surf
        coast, coastline: beach, ocean, cliff, lighthouse
        wave
        lake: pond, lakeside
        river: stream, creek, canal, rapids
        waterfall: cascade
        water: ocean, lake, river, pond, sea, pool, waterfall
        island
        mountain, peak, summit, alps: hill, cliff, mountain range, mountainside
        hill
        canyon, gorge: cliff, ravine
        cliff
        cave: cavern
        volcano: lava
        forest, wood, woods, woodland, jungle, rainforest
        tree: palm tree, pine tree, oak, blossom tree, evergreen
        fall foliage, autumn leaves, fall leaves, fall colors, fall colours, autumn colors, foliage: autumn, orange leaves, red leaves, yellow leaves, colorful leaves
        flower, blossom, bloom, wildflower, bouquet: rose, tulip, sunflower, daisy, lily, orchid, cherry blossom, lavender, poppy, dandelion, floral
        garden: flower bed, vegetable garden, gardening, greenhouse
        plant: flower, cactus, fern, potted plant, houseplant, succulent, shrub, bush
        field, meadow: grassy field, pasture
        desert: sand dune, dune, cactus
        snow, snowy, snowfall: snowman, skiing, ski, skier, snowboard, snowboarding, snowboarder, sled, sledding, snow-covered, snowball, blizzard, snowstorm
        snowman, snowmen
        ice, icy, frozen: icicle, glacier, frost
        rain, rainy, raining, rainstorm: umbrella, raincoat, puddle, wet street
        umbrella, parasol
        fog, foggy, mist, misty
        cloud, cloudy
        storm, stormy: lightning, thunderstorm
        rainbow
        sky: cloud, sunset, sunrise, stars, moon
        sunset, sundown, dusk: orange sky, pink sky, sunrise
        sunrise, dawn: sunset, orange sky, pink sky
        moon
        stars, starry, milky way: night sky
        night, nighttime: night sky, lit up at night
        northern lights, aurora
        fire, flame: bonfire, campfire, fireplace, fire pit
        campfire, bonfire: fire pit
        fireworks, firework: sparkler
        candle: candlelight
        light, lights: string lights, christmas lights, neon, lantern
        city, downtown, urban, cityscape, skyline: street, skyscraper, tall building, high-rise
        street, road, avenue, alley, city street: crosswalk, sidewalk, intersection, highway
        building, architecture: skyscraper, tower, church, castle, house, cathedral, temple, barn
        church, cathedral, chapel: steeple, stained glass
        temple, shrine: pagoda
        castle, palace, fortress: castle ruins
        ruins
        tower: clock tower, bell tower, lighthouse
        lighthouse
        bridge
        house: cottage, cabin, farmhouse
        cabin, cottage: log cabin
        barn, farm: tractor, silo, farm animal
        market, farmers market: market stall, produce stand
        shop, store: supermarket, bookstore, shopping
        museum, gallery: exhibit
        statue, sculpture, monument
        mural, graffiti, street art
        sign, signage, signpost: street sign, stop sign, road sign, neon sign, billboard
        fountain
        playground: swing set, slide
        park
        zoo: giraffe, elephant, zebra, lion, tiger, monkey
        amusement park, theme park, funfair, carnival: roller coaster, ferris wheel, carousel, amusement ride, merry-go-round
        school, classroom
        office
        kitchen: stove, oven
        bathroom: toilet, bathtub, shower
        bedroom, bed
        living room, couch, sofa: couch, sofa
        hotel: hotel room
        airport: airplane, terminal, boarding
        stadium, arena: ballpark
        vehicle, transport: car, truck, bus, train, motorcycle, airplane, boat, bicycle, van, tractor, scooter
        car, automobile: suv, sedan, convertible, sports car, taxi, jeep, vintage car, classic car, race car
        truck, lorry: pickup, fire truck, semi-truck, food truck
        van: camper van, rv, minivan
        rv, motorhome, camper, caravan: camper van
        bus: school bus, double-decker
        train, railway, railroad: locomotive, subway, steam engine, tram, train station
        tram, streetcar, trolley
        subway, metro
        motorcycle, motorbike: dirt bike, moped, scooter, motorcyclist
        bicycle, bike, cycle: cycling, cyclist, biking, mountain bike, bike ride, tricycle
        airplane, plane, aeroplane, aircraft: jet, airliner, jetliner, helicopter, biplane, airplane wing
        helicopter
        hot air balloon
        balloon: hot air balloon
        boat, boating: sailboat, canoe, kayak, ship, ferry, yacht, rowboat, motorboat, speedboat, raft, fishing boat, sailing, gondola, canoeing, kayaking
        ship: cruise ship, ferry
        sailboat, sailing: yacht
        canoe, canoeing: kayak, paddling
        kayak, kayaking: canoe, paddling
        food, meal, cuisine, eating, dish, snack: pizza, burger, sandwich, salad, soup, pasta, noodles, sushi, taco, steak, rice, bread, dessert, breakfast, lunch, dinner, fruit, vegetable, seafood, cheese, hot dog, fries, curry, plate of food, barbecue
        breakfast, brunch: pancake, waffle, eggs, omelette, cereal, bacon, croissant
        dinner, lunch, supper: meal, plate of food, dinner table
        dessert, sweets, sweet: cake, ice cream, cookie, donut, doughnut, pie, chocolate, pastry, cupcake, candy, brownie
        cake: cupcake, birthday cake, wedding cake, cheesecake
        cookie, biscuit
        bread: loaf, bagel, baguette, sourdough, toast, bun
        baking, baked goods: bread, cake, cookie, pie, muffin, dough, pastry
        burger, hamburger: cheeseburger
        noodles, pasta: spaghetti, ramen, macaroni, lasagna
        seafood: shrimp, lobster, crab, oyster, fish dish
        fruit: apple, banana, strawberry, grape, watermelon, lemon, berry, berries, peach, pear, pineapple, mango, cherry
        vegetable, veg, veggie: carrot, broccoli, tomato, pepper, cucumber, potato, corn, lettuce, cabbage, pumpkin, onion
        pumpkin: jack-o-lantern
        drink, beverage: coffee, tea, wine, beer, cocktail, juice, smoothie, soda
        coffee, latte, cappuccino, espresso: coffee cup, coffee shop
        tea: teapot, teacup
        wine: wine glass, vineyard, champagne
        beer: brewery, pint
        cocktail: martini
        barbecue, bbq, grill, cookout: grilling
        picnic: picnic blanket, picnic table
        restaurant, cafe, diner: dining, coffee shop
        cooking, cook, baking: chef, stirring, frying
        hiking, hike, trek, trekking: hiker, trail
        camping, camp, campsite, campground: tent, campfire, camper
        climbing, climb, rock climbing, bouldering: climber
        running, run, jogging, marathon: runner, race
        walk, walking, stroll
        swimming, swim, swimmer: pool, swimming pool, snorkeling, diving, swimsuit
        pool, swimming pool
        diving, scuba, snorkeling, snorkelling: scuba diver, underwater
        surfing, surf, surfer: surfboard, riding a wave, kitesurfing, windsurfing, bodyboard
        paddleboarding, paddleboard
        skiing, ski, skier: ski slope, ski lift, ski resort
        snowboarding, snowboard, snowboarder
        sledding, sled, sledge, sledging, tobogganing: toboggan
        skateboarding, skateboard, skateboarder, skating: skate park, skater
        ice skating, ice skater: ice rink
        roller skating: roller skate, rollerblade
        fishing, fish, angling: fisherman, fishing rod, fishing pole
        sport: soccer, football, basketball, baseball, tennis, volleyball, hockey, golf, rugby, cricket, swimming, skiing, surfing, skateboarding, gymnastics, boxing, frisbee, lacrosse, softball, badminton, wrestling, karate, race
        soccer: soccer ball, football, soccer game
        football, american football: football game
        basketball: basketball court, basketball hoop
        baseball, softball: batter, pitcher, baseball bat, ballpark, catcher, umpire
        tennis: tennis racket, tennis court, racquet
        volleyball
        hockey: ice hockey
        golf: golf course, golfer, golf club
        gymnastics, gymnast: cartwheel, balance beam
        yoga: yoga mat
        gym, workout: weights, treadmill
        frisbee
        kite: flying a kite
        dancing, dance, dancer: ballet, ballerina
        concert, live music, gig, band, music: guitar, singer, singing, musician, stage, drum, piano, violin, performing, microphone, orchestra, choir, band
        performance, theater, theatre, play, recital: stage, performing, actor, dancer
        guitar: guitarist
        piano: pianist
        gaming, video game, game console: game controller
        board game, card game, chess: playing cards, chessboard, puzzle
        toy: lego, doll, stuffed animal, toy car, toy train, building blocks
        lego: building blocks
        reading, book: bookshelf, library
        art, painting, drawing, artwork, sketch: easel, canvas, mural
        craft, crafts, crafting: knitting, sewing, pottery, crochet, origami
        gardening: planting, watering
        party, celebration: balloon, birthday, party hat, confetti
        birthday: birthday cake, birthday party, blowing out candles
        christmas, xmas, christmas eve, christmas day, holiday lights: christmas tree, santa, wreath, stocking, christmas lights, christmas ornament
        christmas tree
        new year, new year eve, new year day: fireworks, party hat, confetti, champagne, sparkler
        santa, santa claus
        halloween: jack-o-lantern, costume, trick or treat
        costume, dress-up, fancy dress: costumed, dressed as
        easter: easter egg, easter basket, easter bunny
        thanksgiving: roast turkey
        hanukkah, chanukah, hanukah, chanukkah, hannukah: menorah, hanukkiah, dreidel
        diwali, deepavali, divali: diya, rangoli, oil lamp, clay lamp
        eid, eid al fitr, eid al adha, eid mubarak
        lunar new year, chinese new year, spring festival, tet, seollal: lion dance, dragon dance, lion costume, dragon costume, dragon parade, red envelope, red lantern, chinese lantern
        wedding, marriage: bride, groom, wedding dress, wedding cake, bouquet
        graduation, graduate: cap and gown, graduation cap, diploma
        parade: marching band, float
        dress, gown: wedding dress
        suit, tie, necktie, tuxedo
        hat, cap: cowboy hat, beanie, sun hat, helmet
        glasses, sunglasses
        jewelry, jewellery, ring, necklace: bracelet, earring
        shoe, shoes, sneaker: boot, sandal
        phone, cell phone, smartphone, mobile phone, cellphone
        laptop: notebook computer
        computer, pc: laptop, monitor, keyboard, desktop computer
        tv, television: television screen
        clock, watch: clock tower
        furniture: chair, table, couch, sofa, desk, bookshelf, dresser
        screenshot, screen shot, screengrab
        receipt, bill, invoice
        document, paperwork: receipt, form, letter, certificate, page of text
        recipe: ingredients, cookbook
        ticket: boarding pass
        menu
        map
        note, handwriting, handwritten: sticky note, notebook, whiteboard
        meme
        smile, smiling: laughing, laugh, grin
        fire hydrant
        group photo, group picture: group of people
        sleeping, asleep, sleep, nap, napping, snoozing
        riding, ride: horseback, cyclist, motorcyclist
        driving, drive: driver, steering wheel
        shopping: shopping cart, shopping bag
        working, work: desk, office
        black and white, monochrome
        """

    /// Everything to look for, by the word someone might use, and the words that mean the same as each.
    private static let (kinds, same): ([String: [String]], [String: Set<String>]) = {
        var lines: [(same: [String], kinds: [String])] = []
        for line in list.split(separator: "\n") {
            let halves = line.split(separator: ":", maxSplits: 1).map { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
            lines.append((halves[0], halves.count > 1 ? halves[1] : []))
        }
        // The first line a word starts wins, so "fish" on the fishing line doesn't make every fish a fishing trip.
        var line: [String: Int] = [:]
        for (index, entry) in lines.enumerated() { for word in entry.same where line[word] == nil { line[word] = index } }
        func all(_ index: Int, _ seen: inout Set<Int>) -> [String] {
            guard seen.insert(index).inserted else { return [] }
            return lines[index].same + lines[index].kinds.flatMap { kind in [kind] + (line[kind].map { all($0, &seen) } ?? []) }
        }
        var kinds = line.mapValues { index in
            var seen = Set<Int>()
            return Array(Set(all(index, &seen)))
        }
        // What's only ever listed as a kind is known too, so "hot dogs" isn't taken for dogs.
        for word in lines.flatMap(\.kinds) where kinds[word] == nil { kinds[word] = [word] }
        return (kinds, line.mapValues { Set(lines[$0].same) })
    }()

    /// What people do, on a line with what they do it with. Nobody eating doesn't mean there's no food.
    private static let apart: Set<String> = ["eating", "boating", "reading", "fishing"]

    /// Whether two words mean the same thing: hiking and trekking, but not hiking and trail.
    static func isSame(_ one: String, _ other: String) -> Bool {
        let (a, b) = (forms(one), forms(other))
        if !a.isDisjoint(with: b) { return true }
        guard apart.isDisjoint(with: a), apart.isDisjoint(with: b) else { return false }
        return a.contains { same[$0]?.isDisjoint(with: b) == false }
    }

    /// For these, the list has what gives them away and not only kinds of them. A balloon is still there when it wasn't a party.
    static let fixed = Set(Activity.allCases.map(\.rawValue) + PlaceKind.allCases.map(\.rawValue) + Occasion.allCases.map(\.rawValue))

    /// A sentence without the words for what the owner says isn't in the photo. With no dog, there's no puppy either.
    /// Nil when it doesn't have any of them.
    static func taking(_ names: [String], outOf sentence: String) -> String? {
        guard !names.isEmpty else { return nil }
        let words = split(sentence), known = words.map(forms)
        var gone = Set<Int>()
        for name in names {
            let plain = split(name).joined(separator: " ")
            var phrases: Set<String> = [plain]
            if forms(plain).isDisjoint(with: apart) { for form in forms(plain) { phrases.formUnion(same[form] ?? []) } }
            if !fixed.contains(plain) { phrases.formUnion(kinds(of: plain) ?? []) }
            for phrase in phrases {
                let parts = split(phrase).map(forms)
                guard !parts.isEmpty, parts.count <= words.count else { continue }
                for start in 0...words.count - parts.count where parts.indices.allSatisfy({ !parts[$0].isDisjoint(with: known[start + $0]) }) { gone.formUnion(start..<start + parts.count) }
            }
        }
        return gone.isEmpty ? nil : words.indices.filter { !gone.contains($0) }.map { words[$0] }.joined(separator: " ")
    }

    /// The reader often writes "a person" where someone else would say a man or a child.
    static func isSomeone(_ word: String) -> Bool { !forms(word).isDisjoint(with: someone) }
    private static let someone: Set<String> = ["man", "guy", "gentleman", "woman", "lady", "child", "kid", "kiddo", "youngster", "boy", "girl", "baby", "toddler", "teenager", "teen"]
    /// Words that say someone's there without saying who.
    static let anyone: Set<String> = ["person", "people", "someone"]

    /// The word itself, other words for it, and kinds of it. Nil when it isn't on the list.
    static func kinds(of word: String) -> [String]? { forms(word).lazy.compactMap { kinds[$0] }.first }

    /// The first word of every line: "dog" for the one with puppies on it.
    static let headings: Set<String> = Set(list.split(separator: "\n").map { $0.prefix { $0 != "," && $0 != ":" }.trimmingCharacters(in: .whitespaces) })

    /// Small words, and ones that say nothing about what's in the picture.
    static let empty: Set<String> = Set("""
        a an the this that these those my our your his her their its me us we i you he she they it who which what where when while
        of on in at with and or for from to by into over under near around through throughout during across along about between behind
        is are was were be been being am has have had do did does got get getting went go going gone goes took take taken taking came
        photo photograph picture pic image shot snap album collection gallery library all any anything every everything some something each both together again always
        time day month year season trip visit vacation getaway adventure moment memory outing
        thing stuff lot bunch show find make give want like love please just only more most many much very really so also too even
        doing done having looking seeing made making eat ate eaten eats play plays playing played wear wearing wore worn
        game scene view place spot mid ago last next past first since before after until
        group different other own        not no without except but
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// Words that mean something, but nothing that can be told from a photo. The owner hears that they weren't used.
    static let unusable: Set<String> = Set("""
        best favorite favourite good great nice lovely cute pretty beautiful amazing funny silly fun cool cozy cosy happy sad lazy crazy weird
        special important perfect old new big little small young tiny huge real recent early late morning afternoon evening week weekend daily
        monday tuesday wednesday thursday friday saturday sunday tonight today yesterday
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// People who go by what they are to the owner. They're found by name, so this is only for asking who they are.
    static let relations: Set<String> = Set("""
        mom mum mama mother dad papa daddy mommy mummy father brother sister husband wife grandma grandpa grandmother grandfather granny nana
        uncle aunt auntie cousin son daughter nephew niece boyfriend girlfriend partner grandson granddaughter
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    static let colors: Set<String> = ["red", "orange", "yellow", "green", "blue", "purple", "pink", "brown", "black", "white", "gray", "grey", "gold", "golden", "silver"]

    static func isEmpty(_ word: String) -> Bool { !forms(word).isDisjoint(with: empty) }

    /// Lowercase words, without accents or apostrophes: "Grandma's café" gives grandma and cafe.
    static func split(_ text: String) -> [String] { splitPlain(text) ?? splitAny(text) }

    /// Nearly every caption is plain ASCII, and this does those many times faster. Nil for anything else.
    static func splitPlain(_ text: String) -> [String]? {
        func isLetter(_ byte: UInt8) -> Bool { (97...122).contains(byte | 0x20) }
        func isDigit(_ byte: UInt8) -> Bool { (48...57).contains(byte) }
        var text = text
        return text.withUTF8 { bytes -> [String]? in
            var words: [String] = [], word: [UInt8] = [], index = 0
            while index < bytes.count {
                let byte = bytes[index]
                guard byte < 128 else { return nil }
                if isLetter(byte) { word.append(byte | 0x20) } else if isDigit(byte) { word.append(byte) } else {
                    if !word.isEmpty { words.append(String(decoding: word, as: UTF8.self)); word.removeAll(keepingCapacity: true) }
                    // The 's at the end of a word.
                    if byte == UInt8(ascii: "'"), index + 1 < bytes.count, bytes[index + 1] | 0x20 == UInt8(ascii: "s") {
                        let next = index + 2 < bytes.count ? bytes[index + 2] : UInt8(ascii: " ")
                        if next < 128, !isLetter(next), !isDigit(next), next != UInt8(ascii: "_") { index += 1 }
                    }
                }
                index += 1
            }
            if !word.isEmpty { words.append(String(decoding: word, as: UTF8.self)) }
            return words
        }
    }

    static func splitAny(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "'s\\b", with: "", options: .regularExpression)
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static let irregular = [
        "men": "man", "women": "woman", "children": "child", "wolves": "wolf", "leaves": "leaf", "mice": "mouse", "loaves": "loaf",
    ]

    /// A word and what it could be one or more of. Two words match when these overlap, so it doesn't matter that
    /// "bus" also gives "bu": nothing else does.
    static func forms(_ word: String) -> Set<String> {
        if let one = irregular[word] { return [word, one] }
        guard word.count > 2, word.hasSuffix("s"), !word.hasSuffix("ss"), word != "glasses" else { return [word] }
        let one = String(word.dropLast())
        if word.hasSuffix("ies") { return [word, one, word.dropLast(3) + "y"] }
        return word.hasSuffix("es") ? [word, one, String(word.dropLast(2))] : [word, one]
    }
}
