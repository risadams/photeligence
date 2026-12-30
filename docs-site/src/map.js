// Every page of the docs, in the order they're listed. The list beside a page, the albums on the
// front page, "What next" and the search all come from here. A page in docs/ that isn't here stops
// the build, and so does one that is here and has no file.
//
//   id       the file in docs/, without .md, and the page's address
//   name     what the page is called everywhere but in its own heading
//   group    which of the lists below it's in
//   kicker   the handwritten line above its heading
//   about    one line about it, for the search and for search engines
//   next     pages to suggest at the bottom of it, with the reason the reader is given
//   also     words someone might search for that the page doesn't use itself

export const source = 'https://github.com/risadams/photeligence';

export const groups = [
  { name: 'Start here', hint: 'in this order' },
  { name: 'Four ways to make an album', hint: 'pick any' },
  { name: 'People', hint: 'off until you say so' },
  { name: 'Living with it', hint: 'afterwards' },
  { name: 'Look it up', hint: 'when you need it' },
];

export const pages = [
  {
    id: 'what-it-is',
    name: 'What it is',
    group: 0,
    kicker: 'the short version',
    about: 'The idea in a minute, and the ways to get an album.',
    next: [['what-you-need', 'before you get your hopes up'], ['first-look', 'if you already have it']],
    also: 'overview introduction about intro free',
  },
  {
    id: 'what-you-need',
    name: 'What you need',
    group: 0,
    kicker: 'check this first',
    about: 'Which iPhones, iPads and Macs can run it.',
    next: [['first-look', 'you’re all set'], ['limits', 'or see what it can’t do']],
    also: 'requirements compatible download install price cost app store testflight model version old',
  },
  {
    id: 'first-look',
    name: 'Your first look',
    group: 0,
    kicker: 'open it up',
    about: 'Let it in, then watch the first albums turn up.',
    next: [['say-yes', 'there’s probably a trip waiting'], ['devices', 'so your Mac can help']],
    also: 'permission setup begin start slow reading battery time long',
  },
  {
    id: 'say-yes',
    name: 'Say yes to an album',
    group: 0,
    kicker: 'you get the last word',
    about: 'Leave photos out, fix the name, then put it in Photos.',
    next: [['change-your-mind', 'every yes has an undo'], ['describe', 'now ask for one of your own']],
    also: 'approve create proposal suggestion decline dismiss rename remove',
  },
  {
    id: 'ready-made',
    name: 'Ready-made albums',
    group: 1,
    kicker: 'it just finds them',
    about: 'Places you go back to, holidays, and things you do a lot.',
    next: [['trips', 'the other thing it finds by itself'], ['describe', 'if yours isn’t there']],
    also: 'automatic location town park sports halloween christmas easter categories',
  },
  {
    id: 'trips',
    name: 'Trips',
    group: 1,
    kicker: 'you went somewhere',
    about: 'What counts as a trip, and why one might be missing.',
    next: [['rules', 'for the trip it missed'], ['ready-made', 'places you keep going back to']],
    also: 'vacation holiday travel journey distance away gps',
  },
  {
    id: 'describe',
    name: 'Describe it',
    group: 1,
    kicker: 'say it however you like',
    about: 'Type what you’re after, and see what it understood.',
    next: [['rules', 'when words won’t pin it down'], ['naming', 'so “Annie” means your Annie']],
    also: 'search type words find prompt ask sentence language',
  },
  {
    id: 'rules',
    name: 'Build a rule',
    group: 1,
    kicker: 'you spell it out',
    about: 'Exactly who, where, when and what, and what to leave out.',
    next: [['new-photos', 'your rule keeps working'], ['describe', 'the quicker way in']],
    also: 'smart album filter exclude without conditions query',
  },
  {
    id: 'faces',
    name: 'Face matching',
    group: 2,
    kicker: 'your call',
    about: 'Turning it on, turning it off, and where faces stay.',
    next: [['naming', 'it’ll have questions'], ['privacy', 'if you’d like the fine print']],
    also: 'recognition biometric people detect delete children kids',
  },
  {
    id: 'naming',
    name: 'Naming people',
    group: 2,
    kicker: 'introductions',
    about: 'Say who someone is once, and they get an album.',
    next: [['contacts', 'less typing'], ['describe', 'now you can ask for them by name']],
    also: 'who person stranger merge same twice duplicate',
  },
  {
    id: 'contacts',
    name: 'Names from Contacts',
    group: 2,
    kicker: 'it has a guess',
    about: 'Let your contact photos suggest who’s who.',
    next: [['naming', 'you still have the last word'], ['settings', 'where the switch is']],
    also: 'address book permission suggest',
  },
  {
    id: 'new-photos',
    name: 'When new photos arrive',
    group: 3,
    kicker: 'it keeps up',
    about: 'New photos come back as a question, never quietly.',
    next: [['change-your-mind', 'if you said yes too fast'], ['devices', 'read them on the Mac instead']],
    also: 'update add automatically background sync more',
  },
  {
    id: 'change-your-mind',
    name: 'Change your mind',
    group: 3,
    kicker: 'happens to everyone',
    about: 'What you can undo, for how long, and what you can’t.',
    next: [['new-photos', 'what it remembers'], ['trouble', 'if it’s more than that']],
    also: 'undo delete erase remove mistake restore bring back rename album',
  },
  {
    id: 'devices',
    name: 'On all your devices',
    group: 3,
    kicker: 'many hands',
    about: 'They split the work and share the answers, through your iCloud.',
    next: [['layout', 'where things are on each one'], ['privacy', 'what goes through iCloud']],
    also: 'sync icloud share account storage full signed',
  },
  {
    id: 'layout',
    name: 'iPhone, iPad and Mac',
    group: 3,
    kicker: 'same app, more room',
    about: 'Where everything is on each one, and the keys.',
    next: [['settings', 'every switch there is'], ['devices', 'get them working together']],
    also: 'keyboard shortcuts sidebar tabs window menu text size accessibility dark',
  },
  {
    id: 'settings',
    name: 'Settings',
    group: 4,
    kicker: 'not many, promise',
    about: 'Every switch, what it starts as, and what it does.',
    next: [['faces', 'the big one'], ['first-look', 'why reading takes a while']],
    also: 'preferences options delete erase reset wipe pause charging battery cellular data switch',
  },
  {
    id: 'privacy',
    name: 'What it does with your photos',
    group: 4,
    kicker: 'they’re yours',
    about: 'The privacy policy, in words you can read.',
    next: [['faces', 'the part people ask about'], ['settings', 'where the switches are']],
    also: 'privacy policy delete erase wipe security tracking data upload ai training gdpr cloud',
  },
  {
    id: 'trouble',
    name: 'When something’s wrong',
    group: 4,
    kicker: 'deep breath',
    about: 'What you see, and what to do about it.',
    next: [['limits', 'maybe it just can’t'], ['settings', 'maybe it’s a switch']],
    also: 'troubleshooting problem error help bug crash broken working fix stuck support',
  },
  {
    id: 'limits',
    name: 'What it doesn’t do yet',
    group: 4,
    kicker: 'honestly',
    about: 'Videos, pets’ names, and things it gets wrong.',
    next: [['describe', 'it can do this, though'], ['trouble', 'if it should work and doesn’t']],
    also: 'missing roadmap planned video language accuracy mistakes pets',
  },
  {
    id: 'thanks',
    name: 'Thanks to',
    group: 4,
    kicker: 'standing on shoulders',
    about: 'Whose work it leans on, and on what terms.',
    next: [['what-it-is', 'back to the start'], ['privacy', 'what those models get to see']],
    also: 'credits license licence open source attribution geonames siglip auraface fonts made place names photos stock',
  },
];

export const page = (id) => pages.find((one) => one.id === id);
