# Class order the app expects (see the label loaders in MainActivity.kt).
# A model's output index i means LABELS[lang][i].
ASL_LABELS = [chr(c) for c in range(ord("A"), ord("Z") + 1)] + ["del", "nothing", "space"]
NUM_LABELS = [str(d) for d in range(10)]

# Pakistani Sign Language alphabet. Names are the class-folder names of the
# Kaggle dataset jalalkhan912/pakistani-sign-language; value = Urdu letter.
# Name→letter pairs follow hasaniqbal777/pakistan-sign-language, whose folders
# carry both ("Hay ہ", "hey ح", "Daal ڈ" = our Ddaal).
PSL_URDU = {
    "Aliph": "ا", "Bay": "ب", "Pay": "پ", "Tay": "ت", "Tey": "ٹ", "Thay": "ث",
    "Jeem": "ج", "Chay": "چ", "Hay": "ہ", "Khay": "خ", "Daal": "د", "Ddaal": "ڈ",
    "Dhaal": "ذ", "Ray": "ر", "aRay": "ڑ", "Zay": "ز", "Djay": "ژ", "Seen": "س",
    "Sheen": "ش", "Suaad": "ص", "Dhuaad": "ض", "Toay_n": "ط", "Zoay_n": "ظ",
    "Ain": "ع", "Ghain": "غ", "Fay": "ف", "Quaaf": "ق", "Kaaf": "ک", "Gaaf": "گ",
    "Laam": "ل", "Meem": "م", "Noon": "ن", "Vao": "و", "hey": "ح", "Hamza": "ء",
    "Chhoti yeh": "ی", "Bari yeh": "ے",
}
PSL_LABELS = list(PSL_URDU)

# Famous hand gestures (static, one frame). "other" is a catch-all for any hand
# that is not one of the gestures, so a random hand is not forced into one.
GEST_LABELS = ["phone", "victory", "thumbs_up", "i_love_you", "other"]

LABELS = {"asl": ASL_LABELS, "num": NUM_LABELS, "psl": PSL_LABELS, "gest": GEST_LABELS}


def label_lines(lang):
    """Lines of the app's labels file (PSL lines are 'Name|اردو')."""
    if lang == "psl":
        return [f"{n}|{PSL_URDU[n]}" for n in PSL_LABELS]
    return list(LABELS[lang])
