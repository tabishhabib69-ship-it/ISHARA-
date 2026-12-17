/// Display names for the word models' dataset labels.
class WordLabels {
  /// Dataset classes that are not words, never shown or predicted.
  static const hidden = {'nothing', 's', 'left_hand', 'test2'};

  /// ASL words the model confuses most on unseen signers (F1 < 0.45 on the
  /// test set); left out so they stop stealing other words' predictions.
  static const weakAsl = {'listen', 'go', 'give', 'look'};

  static bool isShown(String key, String label) =>
      !hidden.contains(label) && !(key == 'aslw' && weakAsl.contains(label));

  static const _english = {
    'thumbs_up': 'Thumbs up',
    'i_love_you': 'I love you',
    'thankyou': 'Thank you',
    'assalam-o-alaikum': 'Assalam-o-Alaikum',
    'donttouch': "Don't touch",
    'excuseme': 'Excuse me',
    'facelotion': 'Face lotion',
    'goodbye': 'Goodbye',
    'goodmorning': 'Good morning',
    'have_a_good_day': 'Have a good day',
    'ihaveacomplaint': 'I have a complaint',
    'welldone': 'Well done',
    'policecar': 'Police car',
    'nailcutter': 'Nail cutter',
    'mobile_phone': 'Mobile phone',
    'color_pencils': 'Colour pencils',
    'aircrash': 'Air crash',
    'lifejacket': 'Life jacket',
    'atm': 'ATM',
  };

  static const _urdu = {
    // Gestures model (shown in the Gestures mode).
    'phone': 'فون',
    'victory': 'فتح',
    'thumbs_up': 'ٹھیک ہے',
    'i_love_you': 'آئی لو یو',
    'absolutely': 'بالکل',
    'aircrash': 'ہوائی حادثہ',
    'airplane': 'ہوائی جہاز',
    'all': 'سب',
    'also': 'بھی',
    'arrival': 'آمد',
    'assalam-o-alaikum': 'السلام علیکم',
    'atm': 'اے ٹی ایم',
    'bald': 'گنجا',
    'beach': 'ساحل',
    'beak': 'چونچ',
    'bear': 'ریچھ',
    'beard': 'داڑھی',
    'bed': 'بستر',
    'bench': 'بینچ',
    'bicycle': 'سائیکل',
    'bird': 'پرندہ',
    'both': 'دونوں',
    'bridge': 'پل',
    'bring': 'لاؤ',
    'bulb': 'بلب',
    'cartoon': 'کارٹون',
    'chimpanzee': 'چمپینزی',
    'color_pencils': 'رنگین پنسلیں',
    'come': 'آؤ',
    'cow': 'گائے',
    'crow': 'کوا',
    'cupboard': 'الماری',
    'deer': 'ہرن',
    'doctor': 'ڈاکٹر',
    'dog': 'کتا',
    'donttouch': 'مت چھوئیں',
    'door': 'دروازہ',
    'elephant': 'ہاتھی',
    'excuseme': 'معاف کیجیے',
    'facelotion': 'چہرے کا لوشن',
    'fan': 'پنکھا',
    'garden': 'باغ',
    'generator': 'جنریٹر',
    'give': 'دو',
    'goodbye': 'خدا حافظ',
    'goodmorning': 'صبح بخیر',
    'have_a_good_day': 'آپ کا دن اچھا گزرے',
    'hello': 'ہیلو',
    'help': 'مدد',
    'hungry': 'بھوکا',
    'ihaveacomplaint': 'مجھے شکایت ہے',
    'lifejacket': 'لائف جیکٹ',
    'mine': 'میرا',
    'mobile_phone': 'موبائل فون',
    'nailcutter': 'نیل کٹر',
    'need': 'ضرورت',
    'peacock': 'مور',
    'policecar': 'پولیس کار',
    'razor': 'استرا',
    'shampoo': 'شیمپو',
    'shower': 'شاور',
    'sunglasses': 'دھوپ کا چشمہ',
    'thankyou': 'شکریہ',
    'tissue': 'ٹشو',
    'toothbrush': 'ٹوتھ برش',
    'toothpaste': 'ٹوتھ پیسٹ',
    'umbrella': 'چھتری',
    'want': 'چاہیے',
    'water': 'پانی',
    'we': 'ہم',
    'welldone': 'شاباش',
    'where': 'کہاں',
    'who': 'کون',
    'you': 'آپ',
  };


  /// Urdu meanings of the ASL words, used only by the Learn screens (the PSL
  /// map above is what the recogniser and text-to-sign use).
  static const _urduAsl = {
    'bad': 'برا',
    'boy': 'لڑکا',
    'brother': 'بھائی',
    'bye': 'خدا حافظ',
    'car': 'گاڑی',
    'dad': 'ابو',
    'drink': 'پینا',
    'find': 'ڈھونڈنا',
    'fine': 'ٹھیک',
    'finish': 'ختم',
    'food': 'کھانا',
    'girl': 'لڑکی',
    'go': 'جانا',
    'happy': 'خوش',
    'hear': 'سننا',
    'home': 'گھر',
    'hot': 'گرم',
    'later': 'بعد میں',
    'like': 'پسند',
    'listen': 'سنو',
    'look': 'دیکھو',
    'mad': 'غصہ',
    'man': 'آدمی',
    'milk': 'دودھ',
    'mom': 'امی',
    'morning': 'صبح',
    'night': 'رات',
    'no': 'نہیں',
    'now': 'ابھی',
    'person': 'شخص',
    'please': 'براہ کرم',
    'police': 'پولیس',
    'read': 'پڑھنا',
    'sad': 'اداس',
    'see': 'دیکھنا',
    'sick': 'بیمار',
    'sleep': 'سونا',
    'sleepy': 'نیند میں',
    'talk': 'بات کرنا',
    'thirsty': 'پیاسا',
    'tomorrow': 'کل',
    'wait': 'انتظار',
    'why': 'کیوں',
    'yes': 'جی ہاں',
  };

  /// Urdu meaning of [label], for either word set (null if none).
  static String? urduAny(String label) => _urdu[label] ?? _urduAsl[label];

  /// Name of a word in the app's current language (Learn screens).
  static String localized(String label, {required bool urdu}) =>
      urdu ? (urduAny(label) ?? english(label)) : english(label);

  /// The same word in the other language, shown smaller underneath.
  static String? alternate(String label, {required bool urdu}) {
    final u = urduAny(label);
    if (u == null) return null;
    return urdu ? english(label) : u;
  }

  /// "thankyou" → "Thank you".
  static String english(String label) {
    final known = _english[label];
    if (known != null) return known;
    final s = label.replaceAll('_', ' ').replaceAll('-', ' ');
    return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  }

  /// Urdu word for a PSL label, or null if there is none.
  static String? urdu(String label) => _urdu[label];

  /// What to show for [label] from model [key] (aslw / pslw).
  static String display(String key, String label) =>
      key == 'pslw' ? (_urdu[label] ?? english(label)) : english(label);
}
