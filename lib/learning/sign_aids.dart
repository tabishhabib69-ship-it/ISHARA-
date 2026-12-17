import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';

import '../l10n/app_lang.dart';
import '../services/word_labels.dart';

/// Learning aids that make a sign easier to understand than the hand picture
/// alone: a picture (emoji) of what the sign means, an example sentence, and,
/// for letters, a familiar word that starts with it. All of it is bundled, so
/// it works offline.

/// An example sentence for a word, shown under its demo.
class MeaningAid {
  final String exampleEn;
  final String exampleUr;
  const MeaningAid(this.exampleEn, this.exampleUr);
}

/// "A is for Apple" style hint for a letter.
class LetterAid {
  final String wordEn;
  final String wordUr;
  const LetterAid(this.wordEn, this.wordUr);
}

class SignAids {
  /// Meaning pictures for every word in the Words tab (ASL and PSL).
  static const Map<String, MeaningAid> words = {
    // ---- ASL words ----
    'bad': MeaningAid('This food is bad.', 'یہ کھانا برا ہے۔'),
    'boy': MeaningAid('The boy is playing.', 'لڑکا کھیل رہا ہے۔'),
    'brother': MeaningAid('My brother is tall.', 'میرا بھائی لمبا ہے۔'),
    'bye': MeaningAid('Bye, see you soon!', 'خدا حافظ، جلد ملیں گے!'),
    'car': MeaningAid('The car is red.', 'گاڑی سرخ ہے۔'),
    'dad': MeaningAid('Dad is at work.', 'ابو کام پر ہیں۔'),
    'drink': MeaningAid('I want to drink juice.', 'میں جوس پینا چاہتا ہوں۔'),
    'find': MeaningAid('I cannot find my keys.', 'مجھے اپنی چابیاں نہیں مل رہیں۔'),
    'fine': MeaningAid('I am fine, thank you.', 'میں ٹھیک ہوں، شکریہ۔'),
    'finish': MeaningAid('I finished my homework.', 'میں نے اپنا کام ختم کر لیا۔'),
    'food': MeaningAid('The food is ready.', 'کھانا تیار ہے۔'),
    'girl': MeaningAid('The girl is reading.', 'لڑکی پڑھ رہی ہے۔'),
    'go': MeaningAid('Let us go home.', 'چلو گھر چلتے ہیں۔'),
    'happy': MeaningAid('I am happy today.', 'میں آج خوش ہوں۔'),
    'hear': MeaningAid('I can hear music.', 'مجھے موسیقی سنائی دے رہی ہے۔'),
    'home': MeaningAid('I am going home.', 'میں گھر جا رہا ہوں۔'),
    'hot': MeaningAid('The tea is hot.', 'چائے گرم ہے۔'),
    'later': MeaningAid('See you later.', 'بعد میں ملتے ہیں۔'),
    'like': MeaningAid('I like this.', 'مجھے یہ پسند ہے۔'),
    'listen': MeaningAid('Listen to me.', 'میری بات سنو۔'),
    'look': MeaningAid('Look at that bird.', 'اس پرندے کو دیکھو۔'),
    'mad': MeaningAid('He is mad at me.', 'وہ مجھ سے غصہ ہے۔'),
    'man': MeaningAid('The man is walking.', 'آدمی چل رہا ہے۔'),
    'milk': MeaningAid('I drink milk every day.', 'میں روز دودھ پیتا ہوں۔'),
    'mom': MeaningAid('Mom is cooking.', 'امی کھانا پکا رہی ہیں۔'),
    'morning': MeaningAid('Good morning!', 'صبح بخیر!'),
    'night': MeaningAid('Good night!', 'شب بخیر!'),
    'no': MeaningAid('No, thank you.', 'نہیں، شکریہ۔'),
    'now': MeaningAid('Do it now.', 'ابھی کرو۔'),
    'person': MeaningAid('A person is at the door.', 'دروازے پر ایک شخص ہے۔'),
    'please': MeaningAid('Please help me.', 'براہ کرم میری مدد کریں۔'),
    'police': MeaningAid('Call the police.', 'پولیس کو بلائیں۔'),
    'read': MeaningAid('I read a book.', 'میں کتاب پڑھتا ہوں۔'),
    'sad': MeaningAid('She is sad.', 'وہ اداس ہے۔'),
    'see': MeaningAid('I can see you.', 'میں آپ کو دیکھ سکتا ہوں۔'),
    'sick': MeaningAid('I am sick today.', 'میں آج بیمار ہوں۔'),
    'sleep': MeaningAid('The baby is asleep.', 'بچہ سو رہا ہے۔'),
    'sleepy': MeaningAid('I am sleepy.', 'مجھے نیند آ رہی ہے۔'),
    'talk': MeaningAid('Let us talk.', 'آؤ بات کریں۔'),
    'thirsty': MeaningAid('I am thirsty.', 'مجھے پیاس لگی ہے۔'),
    'tomorrow': MeaningAid('See you tomorrow.', 'کل ملیں گے۔'),
    'wait': MeaningAid('Please wait here.', 'براہ کرم یہاں انتظار کریں۔'),
    'why': MeaningAid('Why are you late?', 'آپ دیر سے کیوں آئے؟'),
    'yes': MeaningAid('Yes, I agree.', 'جی ہاں، میں متفق ہوں۔'),
    // ---- PSL words ----
    'absolutely': MeaningAid('Absolutely, you are right!', 'بالکل، آپ ٹھیک کہتے ہیں!'),
    'aircrash': MeaningAid('The air crash was on the news.', 'ہوائی حادثے کی خبر آئی تھی۔'),
    'airplane': MeaningAid('The airplane is flying.', 'ہوائی جہاز اڑ رہا ہے۔'),
    'all': MeaningAid('Everyone is here.', 'سب یہاں ہیں۔'),
    'also': MeaningAid('I want tea also.', 'مجھے چائے بھی چاہیے۔'),
    'arrival': MeaningAid('The arrival is at five.', 'آمد پانچ بجے ہے۔'),
    'assalam-o-alaikum': MeaningAid('Assalam-o-Alaikum! (peace be upon you)', 'السلام علیکم!'),
    'atm': MeaningAid('I need to use the ATM.', 'مجھے اے ٹی ایم استعمال کرنا ہے۔'),
    'bald': MeaningAid('He is bald.', 'وہ گنجا ہے۔'),
    'beach': MeaningAid('We went to the beach.', 'ہم ساحل پر گئے۔'),
    'beak': MeaningAid('The bird has a small beak.', 'پرندے کی چھوٹی چونچ ہے۔'),
    'bear': MeaningAid('A bear lives in the forest.', 'ریچھ جنگل میں رہتا ہے۔'),
    'beard': MeaningAid('He has a long beard.', 'اس کی لمبی داڑھی ہے۔'),
    'bed': MeaningAid('The bed is soft.', 'بستر نرم ہے۔'),
    'bench': MeaningAid('Sit on the bench.', 'بینچ پر بیٹھ جائیں۔'),
    'bicycle': MeaningAid('I ride a bicycle.', 'میں سائیکل چلاتا ہوں۔'),
    'bird': MeaningAid('The bird is singing.', 'پرندہ گا رہا ہے۔'),
    'both': MeaningAid('Both are my friends.', 'دونوں میرے دوست ہیں۔'),
    'bridge': MeaningAid('We crossed the bridge.', 'ہم نے پل پار کیا۔'),
    'bring': MeaningAid('Please bring water.', 'براہ کرم پانی لاؤ۔'),
    'bulb': MeaningAid('The bulb is on.', 'بلب جل رہا ہے۔'),
    'cartoon': MeaningAid('Kids love cartoons.', 'بچے کارٹون پسند کرتے ہیں۔'),
    'chimpanzee': MeaningAid('The chimpanzee is climbing.', 'چمپینزی چڑھ رہا ہے۔'),
    'color_pencils': MeaningAid('I draw with colour pencils.', 'میں رنگین پنسلوں سے تصویر بناتا ہوں۔'),
    'come': MeaningAid('Come here.', 'یہاں آؤ۔'),
    'cow': MeaningAid('The cow gives milk.', 'گائے دودھ دیتی ہے۔'),
    'crow': MeaningAid('A crow sits on the wall.', 'کوا دیوار پر بیٹھا ہے۔'),
    'cupboard': MeaningAid('Put it in the cupboard.', 'اسے الماری میں رکھ دو۔'),
    'deer': MeaningAid('The deer is running.', 'ہرن دوڑ رہا ہے۔'),
    'doctor': MeaningAid('I need a doctor.', 'مجھے ڈاکٹر چاہیے۔'),
    'dog': MeaningAid('The dog is barking.', 'کتا بھونک رہا ہے۔'),
    'donttouch': MeaningAid("Don't touch that.", 'اسے مت چھوئیں۔'),
    'door': MeaningAid('Close the door.', 'دروازہ بند کر دو۔'),
    'elephant': MeaningAid('The elephant is huge.', 'ہاتھی بہت بڑا ہے۔'),
    'excuseme': MeaningAid('Excuse me, may I pass?', 'معاف کیجیے، کیا میں گزر سکتا ہوں؟'),
    'facelotion': MeaningAid('I use face lotion.', 'میں چہرے کا لوشن لگاتا ہوں۔'),
    'fan': MeaningAid('Turn on the fan.', 'پنکھا چلا دو۔'),
    'garden': MeaningAid('The garden is beautiful.', 'باغ خوبصورت ہے۔'),
    'generator': MeaningAid('Start the generator.', 'جنریٹر چلا دو۔'),
    'give': MeaningAid('Please give me the book.', 'براہ کرم مجھے کتاب دیں۔'),
    'goodbye': MeaningAid('Goodbye, take care!', 'خدا حافظ، اپنا خیال رکھنا!'),
    'goodmorning': MeaningAid('Good morning!', 'صبح بخیر!'),
    'have_a_good_day': MeaningAid('Have a good day!', 'آپ کا دن اچھا گزرے!'),
    'hello': MeaningAid('Hello, how are you?', 'ہیلو، آپ کیسے ہیں؟'),
    'help': MeaningAid('Please help me.', 'براہ کرم میری مدد کریں۔'),
    'hungry': MeaningAid('I am hungry.', 'مجھے بھوک لگی ہے۔'),
    'ihaveacomplaint': MeaningAid('I have a complaint.', 'مجھے شکایت ہے۔'),
    'lifejacket': MeaningAid('Wear the life jacket.', 'لائف جیکٹ پہن لو۔'),
    'mine': MeaningAid('This bag is mine.', 'یہ بیگ میرا ہے۔'),
    'mobile_phone': MeaningAid('My mobile phone is ringing.', 'میرا موبائل فون بج رہا ہے۔'),
    'nailcutter': MeaningAid('Where is the nail cutter?', 'نیل کٹر کہاں ہے؟'),
    'need': MeaningAid('I need help.', 'مجھے مدد کی ضرورت ہے۔'),
    'peacock': MeaningAid('The peacock opened its feathers.', 'مور نے اپنے پر پھیلا دیے۔'),
    'policecar': MeaningAid('A police car is coming.', 'پولیس کار آ رہی ہے۔'),
    'razor': MeaningAid('He uses a razor.', 'وہ استرا استعمال کرتا ہے۔'),
    'shampoo': MeaningAid('I wash my hair with shampoo.', 'میں شیمپو سے بال دھوتا ہوں۔'),
    'shower': MeaningAid('I take a shower.', 'میں شاور لیتا ہوں۔'),
    'sunglasses': MeaningAid('She wears sunglasses.', 'اس نے دھوپ کا چشمہ پہنا ہے۔'),
    'thankyou': MeaningAid('Thank you very much!', 'بہت شکریہ!'),
    'tissue': MeaningAid('Give me a tissue.', 'مجھے ٹشو دو۔'),
    'toothbrush': MeaningAid('Brush with a toothbrush.', 'ٹوتھ برش سے دانت صاف کرو۔'),
    'toothpaste': MeaningAid('Put toothpaste on the brush.', 'برش پر ٹوتھ پیسٹ لگاؤ۔'),
    'umbrella': MeaningAid('Take an umbrella, it may rain.', 'چھتری لے جاؤ، بارش ہو سکتی ہے۔'),
    'want': MeaningAid('I want some water.', 'مجھے پانی چاہیے۔'),
    'water': MeaningAid('Drink clean water.', 'صاف پانی پیو۔'),
    'we': MeaningAid('We are friends.', 'ہم دوست ہیں۔'),
    'welldone': MeaningAid('Well done!', 'شاباش!'),
    'where': MeaningAid('Where is the station?', 'اسٹیشن کہاں ہے؟'),
    'who': MeaningAid('Who is at the door?', 'دروازے پر کون ہے؟'),
    'you': MeaningAid('How are you?', 'آپ کیسے ہیں؟'),
  };

  static const Map<String, LetterAid> aslLetters = {
    'A': LetterAid('Apple', 'سیب'),
    'B': LetterAid('Ball', 'گیند'),
    'C': LetterAid('Cat', 'بلی'),
    'D': LetterAid('Dog', 'کتا'),
    'E': LetterAid('Elephant', 'ہاتھی'),
    'F': LetterAid('Fish', 'مچھلی'),
    'G': LetterAid('Grapes', 'انگور'),
    'H': LetterAid('House', 'گھر'),
    'I': LetterAid('Ice cream', 'آئس کریم'),
    'J': LetterAid('Juice', 'جوس'),
    'K': LetterAid('Kite', 'پتنگ'),
    'L': LetterAid('Lion', 'شیر'),
    'M': LetterAid('Moon', 'چاند'),
    'N': LetterAid('Nest', 'گھونسلا'),
    'O': LetterAid('Orange', 'مالٹا'),
    'P': LetterAid('Pencil', 'پنسل'),
    'Q': LetterAid('Queen', 'ملکہ'),
    'R': LetterAid('Rainbow', 'قوس قزح'),
    'S': LetterAid('Sun', 'سورج'),
    'T': LetterAid('Tree', 'درخت'),
    'U': LetterAid('Umbrella', 'چھتری'),
    'V': LetterAid('Van', 'وین'),
    'W': LetterAid('Watch', 'گھڑی'),
    'X': LetterAid('X-ray', 'ایکس رے'),
    'Y': LetterAid('Yo-yo', 'یو یو'),
    'Z': LetterAid('Zebra', 'زیبرا'),
  };

  /// Urdu letters: a familiar word using the letter (the letter is highlighted
  /// by the caption, e.g. "ب سے بطخ").
  static const Map<String, LetterAid> pslLetters = {
    'ا': LetterAid('Owl', 'الو'),
    'ب': LetterAid('Duck', 'بطخ'),
    'پ': LetterAid('Kite', 'پتنگ'),
    'ت': LetterAid('Butterfly', 'تتلی'),
    'ٹ': LetterAid('Cap', 'ٹوپی'),
    'ث': LetterAid('Fruit', 'ثمر'),
    'ج': LetterAid('Airplane', 'جہاز'),
    'چ': LetterAid('Sparrow', 'چڑیا'),
    'ح': LetterAid('Halwa (sweet)', 'حلوہ'),
    'خ': LetterAid('Rabbit', 'خرگوش'),
    'د': LetterAid('Door', 'دروازہ'),
    'ڈ': LetterAid('Box', 'ڈبہ'),
    'ذ': LetterAid('Mind', 'ذہن'),
    'ر': LetterAid('Roti (bread)', 'روٹی'),
    'ڑ': LetterAid('Mountain (ends with ڑ)', 'پہاڑ'),
    'ز': LetterAid('Giraffe', 'زرافہ'),
    'ژ': LetterAid('Hail', 'ژالہ باری'),
    'س': LetterAid('Apple', 'سیب'),
    'ش': LetterAid('Lion', 'شیر'),
    'ص': LetterAid('Soap', 'صابن'),
    'ض': LetterAid('Feast', 'ضیافت'),
    'ط': LetterAid('Parrot', 'طوطا'),
    'ظ': LetterAid('Vessel / dish', 'ظرف'),
    'ع': LetterAid('Glasses', 'عینک'),
    'غ': LetterAid('Balloon', 'غبارہ'),
    'ف': LetterAid('Fountain', 'فوارہ'),
    'ق': LetterAid('Pen', 'قلم'),
    'ک': LetterAid('Book', 'کتاب'),
    'گ': LetterAid('Cow', 'گائے'),
    'ل': LetterAid('Lemon', 'لیموں'),
    'م': LetterAid('Fish', 'مچھلی'),
    'ن': LetterAid('Tap', 'نل'),
    'و': LetterAid('Homeland', 'وطن'),
    'ہ': LetterAid('Elephant', 'ہاتھی'),
    'ھ': LetterAid('Bear (the "bh" sound)', 'بھالو'),
    'ء': LetterAid('Hamza (a small mark in the middle or end of a word)', 'ہمزہ (لفظ کے بیچ یا آخر میں آتا ہے)'),
    'ی': LetterAid('Gem', 'یاقوت'),
    'ے': LetterAid('Bananas (ends with ے)', 'کیلے'),
  };

  static const _numberWordsEn = [
    'Zero', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine'
  ];
  static const _numberWordsUr = [
    'صفر', 'ایک', 'دو', 'تین', 'چار', 'پانچ', 'چھ', 'سات', 'آٹھ', 'نو'
  ];

  /// Number name for a digit label ("3" -> Three / تین), or null.
  static String? numberName(String label, {required bool urdu}) {
    final n = int.tryParse(label);
    if (n == null || n < 0 || n > 9) return null;
    return urdu ? _numberWordsUr[n] : _numberWordsEn[n];
  }
}

/// Counting dots that pop in one by one for a number sign (0-9).
class CountingDots extends StatefulWidget {
  final int count;
  final Color color;
  const CountingDots({super.key, required this.count, required this.color});

  @override
  State<CountingDots> createState() => _CountingDotsState();
}

class _CountingDotsState extends State<CountingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: Duration(milliseconds: 400 + widget.count * 220))
    ..repeat(reverse: false, period: Duration(milliseconds: 1400 + widget.count * 260));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count == 0) {
      return Text('○', style: TextStyle(fontSize: 34, color: widget.color));
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        // First 70% of the loop pops dots in order, the rest holds them.
        final p = (_c.value / 0.7).clamp(0.0, 1.0) * widget.count;
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < widget.count; i++)
              Transform.scale(
                scale: (p - i).clamp(0.0, 1.0),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration:
                      BoxDecoration(color: widget.color, shape: BoxShape.circle),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Card shown under a letter / number on the sign detail screen.
class LetterAidCard extends StatelessWidget {
  final String label;
  final bool isPsl;
  const LetterAidCard({super.key, required this.label, required this.isPsl});

  @override
  Widget build(BuildContext context) {
    final urdu = isUrdu;
    final numName = SignAids.numberName(label, urdu: urdu);
    final aid = isPsl ? SignAids.pslLetters[label] : SignAids.aslLetters[label];

    Widget? visual;
    String line1;
    String? line2;
    if (numName != null) {
      visual = CountingDots(count: int.parse(label), color: Colors.white);
      line1 = '$label  =  $numName';
      line2 = SignAids.numberName(label, urdu: !urdu);
    } else if (aid != null) {
      visual = null;
      if (isPsl) {
        line1 = urdu ? '$label سے ${aid.wordUr}' : '$label — ${aid.wordEn}';
        line2 = urdu ? aid.wordEn : aid.wordUr;
      } else {
        line1 = urdu
            ? '$label سے ${aid.wordUr}  ($label for ${aid.wordEn})'
            : '$label for ${aid.wordEn}';
        line2 = urdu ? null : aid.wordUr;
      }
    } else {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(
              tr('Remember it like this', 'اسے ایسے یاد رکھیں'),
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 11,
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            if (visual != null) ...[
              SizedBox(height: 70, child: Center(child: visual)),
              const SizedBox(height: 6),
            ],
            Text(line1,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'Poppins')),
            if (line2 != null)
              Text(line2,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 13,
                      fontFamily: 'Poppins')),
          ],
        ),
      ),
    );
  }
}

/// Meaning picture + example sentence for a word (used in the word dialog).
class MeaningAidRow extends StatelessWidget {
  final String word;
  final bool isDark;
  /// Show the Urdu sentence first (PSL words, or the app in Urdu).
  final bool urdu;
  const MeaningAidRow(
      {super.key,
      required this.word,
      required this.isDark,
      required this.urdu});

  @override
  Widget build(BuildContext context) {
    final aid = SignAids.words[word];
    if (aid == null) return const SizedBox.shrink();
    final main = urdu ? aid.exampleUr : aid.exampleEn;
    final other = urdu ? aid.exampleEn : aid.exampleUr;
    final fg = isDark ? Colors.white : const Color(0xFF1E2A44);
    final name = WordLabels.localized(word, urdu: urdu);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF7567F8).withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  urdu ? 'مطلب: $name' : 'Meaning: $name',
                  style: TextStyle(
                      color: const Color(0xFF7567F8),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'Poppins'),
                ),
                const SizedBox(height: 2),
                Text(main,
                    style: TextStyle(
                        color: fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'Poppins',
                        height: 1.35)),
                Text(other,
                    style: TextStyle(
                        color: fg.withValues(alpha: 0.6),
                        fontSize: 12,
                        fontFamily: 'Poppins',
                        height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
