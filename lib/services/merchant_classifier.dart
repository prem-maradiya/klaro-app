/// On-device merchant classifier: turns a payee name (and UPI id) into a
/// category, so most transactions arrive already labelled instead of piling up
/// in the "needs label" tray.
///
/// Measured on a real 1,491-debit SMS history, the parser's small brand list
/// left 1,246 rows unlabelled. Most of them were one of:
///  • known brands and plain Indian shop/food words  → brand + keyword tables
///    (a Dart port of the server's `app/categorizer.py` — keep them in step);
///  • payments to people ("SAI DILIP JADHAV")        → Personal;
///  • money moved between the user's own accounts    → Transfer, kept out of
///    the budget, because it isn't spending at all.
///
/// Pure Dart, no I/O, so it runs anywhere (including the background SMS
/// isolate) and is unit-testable.
class MerchantClassifier {
  MerchantClassifier._();

  // --- Brand fragments (normalized) -> category. ---------------------------
  // Fragments of 4 characters or fewer must match a whole word: as raw
  // substrings "vi" (Vodafone Idea) matched every "Vishal" and "... Service",
  // and "ola" matched "Kolhapur".
  static const Map<String, String> brands = {
    // Food
    'zomato': 'Food', 'swiggy': 'Food', 'eatsure': 'Food', 'faasos': 'Food',
    'behrouz': 'Food', 'ovenstory': 'Food', 'dominos': 'Food',
    'pizzahut': 'Food', 'kfc': 'Food', 'mcdonald': 'Food',
    'mcdelivery': 'Food', 'mcd': 'Food', 'burgerking': 'Food',
    'subway': 'Food', 'eatclub': 'Food', 'starbucks': 'Food',
    'chaayos': 'Food', 'barbeque': 'Food', 'wow': 'Food', 'haldiram': 'Food',
    'bikanervala': 'Food', 'theobroma': 'Food',
    'eternal': 'Food', // Zomato Ltd renamed itself Eternal Ltd in 2025
    // Grocery
    'blinkit': 'Grocery', 'grofers': 'Grocery', 'zepto': 'Grocery',
    'instamart': 'Grocery', 'bigbasket': 'Grocery', 'dmart': 'Grocery',
    'dunzo': 'Grocery', 'jiomart': 'Grocery', 'licious': 'Grocery',
    // Shopping
    'amazon': 'Shopping', 'flipkart': 'Shopping', 'myntra': 'Shopping',
    'ajio': 'Shopping', 'nykaa': 'Shopping', 'meesho': 'Shopping',
    'tatacliq': 'Shopping', 'snapdeal': 'Shopping', 'decathlon': 'Shopping',
    'ikea': 'Shopping', 'croma': 'Shopping', 'reliancedigital': 'Shopping',
    // Transport
    'uber': 'Transport', 'ola': 'Transport', 'olacabs': 'Transport',
    'rapido': 'Transport', 'irctc': 'Transport', 'redbus': 'Transport',
    'makemytrip': 'Transport', 'goibibo': 'Transport', 'indigo': 'Transport',
    'vistara': 'Transport',
    // Fuel
    'hpcl': 'Fuel', 'iocl': 'Fuel', 'bharatpetroleum': 'Fuel', 'bpcl': 'Fuel',
    'indianoil': 'Fuel', 'shell': 'Fuel', 'petrol': 'Fuel', 'fuel': 'Fuel',
    // Entertainment
    'netflix': 'Entertainment', 'spotify': 'Entertainment',
    'hotstar': 'Entertainment', 'disney': 'Entertainment',
    'jiocinema': 'Entertainment', 'primevideo': 'Entertainment',
    'sonyliv': 'Entertainment', 'zee5': 'Entertainment',
    'bookmyshow': 'Entertainment', 'pvr': 'Entertainment',
    'inox': 'Entertainment', 'youtube': 'Entertainment',
    // Games
    'googleplay': 'Games', 'playstore': 'Games', 'steam': 'Games',
    'steamgames': 'Games', 'epicgames': 'Games', 'xbox': 'Games',
    'playstation': 'Games', 'nintendo': 'Games', 'garena': 'Games',
    'freefire': 'Games', 'pubg': 'Games', 'bgmi': 'Games', 'roblox': 'Games',
    'supercell': 'Games', 'riotgames': 'Games',
    // Bills
    'jio': 'Bills', 'myjio': 'Bills', 'airtel': 'Bills', 'vodafone': 'Bills',
    'vi': 'Bills', 'bsnl': 'Bills', 'tatapower': 'Bills', 'adani': 'Bills',
    'electricity': 'Bills', 'mahavitaran': 'Bills', 'gas': 'Bills',
    'broadband': 'Bills', 'actfibernet': 'Bills', 'airfiber': 'Bills',
    'googlecloud': 'Bills',
    // Health
    'pharmeasy': 'Health', '1mg': 'Health', 'netmeds': 'Health',
    'apollo': 'Health', 'practo': 'Health', 'medplus': 'Health',
    'wellness': 'Health', 'pharmacy': 'Health', 'cultfit': 'Health',
    'healthkart': 'Health',
  };

  // --- Keyword rules: first matching rule wins, so order matters. ----------
  static const List<(List<String>, String)> keywordRules = [
    ([
      'cafe', 'kafe', 'restaurant', 'resto', 'hotel', 'kitchen', 'foods',
      'food', 'bakery', 'bakers', 'cake', 'biryani', 'pizza', 'burger',
      'dhaba', 'bhojan', 'sweets', 'sweet', 'juice', 'tea', 'chai', 'coffee',
      'dairy', 'milk', 'canteen', 'mess', 'eatery', 'diner', 'snacks',
      'chinese', 'tiffin', 'ice cream', 'icecream', 'dosa', 'idli', 'caterer',
      'caterers', 'catering', 'roll', 'delight', 'delights', 'veg', 'momos',
      'pav', 'vada', 'misal', 'thali', 'bhel', 'chaat', 'frankie', 'shawarma',
      'kulfi', 'falooda', 'lassi', 'paratha',
    ], 'Food'),
    ([
      'mart', 'supermart', 'store', 'stores', 'grocery', 'kirana',
      'supermarket', 'provision', 'general stores', 'bazaar', 'bazar',
      'vegetables', 'vegetable', 'fruits', 'trader', 'traders', 'trading',
    ], 'Grocery'),
    ([
      'pharma', 'medical', 'medicals', 'medico', 'clinic', 'hospital',
      'chemist', 'drug', 'diagnostic', 'pathology', 'lab', 'dental', 'care',
      'health', 'fitness', 'gym',
    ], 'Health'),
    (['petrol', 'fuel', 'filling', 'petroleum', 'gas station'], 'Fuel'),
    ([
      'travels', 'tours', 'transport', 'cab', 'taxi', 'auto', 'parking',
      'toll', 'metro', 'railway', 'bus',
    ], 'Transport'),
    ([
      'game', 'games', 'gamers', 'gaming', 'esports', 'playstore', 'play store',
    ], 'Games'),
    (['cinema', 'movies', 'multiplex', 'theatre', 'entertainment'],
        'Entertainment'),
    ([
      'salon', 'spa', 'boutique', 'fashion', 'garments', 'footwear',
      'electronics', 'mobile', 'mobiles', 'hardware', 'furniture', 'xerox',
      'stationery', 'stationers', 'printers', 'opticals', 'jewellers',
      'tailor', 'collection',
    ], 'Shopping'),
    ([
      'electricity', 'power', 'water', 'recharge', 'broadband', 'dth',
      'insurance', 'telecom',
    ], 'Bills'),
  ];

  /// Words that mark a business, so a name containing one is never taken for
  /// a person ("SHREE SAI KRUPA", "AARADHYA ENTERPRISES", "SONALI ATUL BANK").
  static const Set<String> _businessWords = {
    'shree', 'shri', 'sri', 'enterprise', 'enterprises', 'traders', 'trader',
    'agency', 'agencies', 'services', 'service', 'solutions', 'pvt', 'private',
    'ltd', 'limited', 'llp', 'inc', 'tech', 'technologies', 'technology',
    'india', 'digital', 'bank', 'payment', 'payments', 'co', 'company', 'corp',
    'corporation', 'industries', 'center', 'centre', 'shop', 'studio', 'club',
    'school', 'college', 'academy', 'institute', 'university', 'foundation',
    'trust', 'society', 'associates', 'brothers', 'bros', 'sons', 'and',
    'the', 'of', 'online', 'app', 'direct', 'pay', 'upi', 'merchant', 'store',
    'stores', 'world', 'house', 'point', 'plaza', 'mall', 'market',
    'junction', 'corner', 'express', 'empire', 'hashtag', 'zero', 'one', 'two',
    'nine', 'debited', 'credited', 'transfer', 'neft', 'imps', 'rtgs',
  };

  static const int _short = 4;

  static String normalize(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static List<String> _words(String s) => RegExp(r'[a-z0-9]+')
      .allMatches(s.toLowerCase())
      .map((m) => m.group(0)!)
      .toList();

  static bool _matches(String fragment, List<String> words, String norm,
      {bool brand = false}) {
    final frag = normalize(fragment);
    if (frag.isEmpty) return false;
    if (fragment.trim().contains(' ') || frag.length > _short) {
      return norm.contains(frag);
    }
    // For short BRANDS, the last word of a long name may be a bank truncation
    // ("MASTER PRUTHVIRAJ VI" is "...VIJAY", not Vi the telco). Keywords are
    // exempt: a trailing "CAFE" or "VEG" is how shop names really end.
    final candidates = brand && words.length >= 3
        ? words.sublist(0, words.length - 1)
        : words;
    return candidates.any((w) => w == frag || w == '${frag}s');
  }

  /// Category from the brand table, then the keyword rules (including a last
  /// word that banks truncated: "Hardcastle Restauran"). Null when unknown.
  static String? categoryFor(String name) {
    final words = _words(name);
    final norm = words.join();
    if (norm.isEmpty) return null;
    final exact = brands[norm];
    if (exact != null) return exact;
    for (final b in brands.entries) {
      if (_matches(b.key, words, norm, brand: true)) return b.value;
    }
    for (final (keywords, category) in keywordRules) {
      for (final kw in keywords) {
        if (_matches(kw, words, norm)) return category;
      }
    }
    if (words.length >= 2 && words.last.length >= 4) {
      final tail = words.last;
      for (final (keywords, category) in keywordRules) {
        for (final kw in keywords) {
          final k = normalize(kw);
          if (k.length > tail.length && k.startsWith(tail)) return category;
        }
      }
    }
    return null;
  }

  static const _honorifics = {'mr', 'mrs', 'ms', 'miss', 'dr', 'smt', 'kum'};

  /// Does this look like an individual's name? Two to four purely alphabetic
  /// words (honorifics dropped), none of them a business word, and nothing the
  /// brand/keyword tables recognise. Single words stay unknown — "DALARAM" or
  /// "Rahmatullah" could be a person or a shop.
  static bool looksLikePerson(String name) {
    final words =
        _words(name).where((w) => !_honorifics.contains(w)).toList();
    if (name.contains('@')) return false; // a UPI id, not a name
    if (words.length < 2 || words.length > 4) return false;
    if (words.any((w) => !RegExp(r'^[a-z]+$').hasMatch(w))) return false;
    if (words.any(_businessWords.contains)) return false;
    // A truncated business word at the end ("AARADHYA ENTERPRIS").
    final tail = words.last;
    if (tail.length >= 4 &&
        _businessWords.any((b) => b.length > tail.length && b.startsWith(tail))) {
      return false;
    }
    // At least one real-looking name word (not just initials).
    if (!words.any((w) => w.length >= 3)) return false;
    return categoryFor(name) == null;
  }

  /// A UPI id that is a bare mobile number ("9824xxxx12@ybl") is an
  /// individual's account — merchants get named handles.
  static bool isPhoneVpa(String? upi) {
    if (upi == null || !upi.contains('@')) return false;
    final local = upi.split('@').first.replaceAll(RegExp(r'[^0-9x]'), '');
    return local.length == 10 && RegExp(r'^[0-9x]+$').hasMatch(local);
  }

  /// Is this payment to the user themself — money moved between their own
  /// accounts? [owner] holds the signed-in user's name and email.
  ///
  /// True when the UPI id is the user's own handle (email local part, with
  /// any "-1" style suffix), or when the payee name carries the user's first
  /// name AND one of their other names. Prefix matching on both sides copes
  /// with banks truncating ("Premkumar Rasikb") and with longer legal names
  /// ("Premkumar" for "Prem"). A first name alone is never enough.
  static bool isSelf(String name, String? upi, Owner? owner) {
    if (owner == null) return false;
    final handle = owner.emailLocal;
    if (handle != null && handle.length >= 4) {
      for (final s in [upi, name]) {
        if (s == null) continue;
        final local = normalize(s.split('@').first.replaceAll(
            RegExp(r'-\d+$'), ''));
        if (local == handle) return true;
      }
    }
    final mine = owner.nameWords;
    if (mine.length < 2) return false;
    final theirs = _words(name);
    if (theirs.length < 2) return false;
    bool same(String a, String b) {
      if (a.length < 3 || b.length < 3) return a == b;
      return a.startsWith(b) || b.startsWith(a);
    }

    if (!same(theirs.first, mine.first)) return false;
    return theirs.skip(1).any(
        (t) => t.length >= 3 && mine.skip(1).any((m) => same(t, m)));
  }

  /// Full decision for an unlabelled payment. Null when nothing is confident
  /// enough — the payment stays in the "needs label" tray.
  static Classification? classify({
    required String merchant,
    String? upi,
    Owner? owner,
  }) {
    if (isSelf(merchant, upi, owner)) {
      return const Classification('Transfer', selfTransfer: true);
    }
    final byName = categoryFor(merchant);
    if (byName != null) return Classification(byName);
    if (looksLikePerson(merchant) || isPhoneVpa(upi)) {
      return const Classification('Personal');
    }
    return null;
  }

  /// A stable key for "the same payee", from the name the bank used. Two
  /// payees match when the keys are equal or one is a truncation of the other
  /// ("SHREE GANPATI T" / "SHREE GANPATI TRADER"); the shorter must still be
  /// long enough to be specific.
  static String payeeKey(String s) => normalize(s.split('@').first);

  static bool samePayee(String a, String b) {
    final x = payeeKey(a), y = payeeKey(b);
    if (x.isEmpty || y.isEmpty) return false;
    if (x == y) return true;
    final (shorter, longer) = x.length <= y.length ? (x, y) : (y, x);
    return shorter.length >= 10 && longer.startsWith(shorter);
  }
}

/// Result of [MerchantClassifier.classify].
class Classification {
  const Classification(this.category, {this.selfTransfer = false});
  final String category;

  /// Money moved between the user's own accounts — not spending, so it is
  /// kept out of the budget.
  final bool selfTransfer;
}

/// Who the user is, for self-transfer detection.
class Owner {
  Owner({String? fullName, String? email})
      : nameWords = RegExp(r'[a-z]+')
            .allMatches((fullName ?? '').toLowerCase())
            .map((m) => m.group(0)!)
            .toList(),
        emailLocal = email == null || !email.contains('@')
            ? null
            : MerchantClassifier.normalize(email.split('@').first);

  final List<String> nameWords;
  final String? emailLocal;
}
