"""Offline palette suggestions for categorical colors, never a color lock or CVD claim.

Fit only on palette descriptions and simulated briefs written for this module.
The held-out reformulations are an authored sanity check, not user feedback.
Run with --train to evaluate, and --output PATH to save the parameters.
"""
from collections import Counter
from functools import lru_cache
import hashlib
import json
import math
from pathlib import Path
import random
import re
import unicodedata

from figure_intent import _features, _predict, _vector

ROOT = Path(__file__).resolve().parents[1]
LIBRARY = ROOT / "palettes/palette-library.yaml"
MODEL = ROOT / "atlas/style-intent.json"
VERSION = "style-softmax-v1"
CODES = tuple(f"B{i:02}" for i in range(1, 21))
REJECT = "other"
EPOCHS = 10
MIN_SCORE = .40
MIN_MARGIN = .20

# Composition seeds, one row per palette. They describe the visual intent,
# not whether a particular mapping will pass contrast or color-vision checks.
DESCRIPTIONS = (
    "水透透的薄荷蓝|想来点清凉的海盐绿|浅海水色|通透的冰蓝绿|浅青配薄荷|淡蓝得像海玻璃|海水泡沫绿|要青绿透明感|aqua seafoam|fresh mint|clear lagoon|sea glass blue|cool mint green",
    "来套浅粉色糖果|奶油感粉粉嫩嫩|柔粉搭奶白|像甜点一样的奶霜|甜美樱花粉|粉色马卡龙|桃粉加米白|樱粉配浅黄|cherry blossom pink|vanilla cream|pastel pink|macaron sweets|strawberry frosting",
    "低饱和灰蓝绿|灰调的鼠尾草|蓝里加多一点灰|像隔了一层雾|带灰的莫兰迪|灰绿和粉蓝|灰蒙蒙的蓝|雾霾蓝配灰绿|muted sage green|dusty blue|misty blue grey|morandi blue|desaturated slate",
    "青柠苏打|亮亮的黄绿|柠檬味儿的配色|鲜黄配浅绿|青苹果那样活泼|酸甜果汁色|亮绿色很跳|气泡汽水的颜色|lime soda|lemon zest|bright citrus|sunny yellow green|fresh lime juice",
    "淡紫薰衣草|要那种丁香色|柔和紫罗兰|浅紫色花海|淡淡的紫藤|鸢尾花的浅紫|紫丁香加一点粉|香芋紫|lavender field|pastel violet|pale lilac|wisteria flowers|soft purple",
    "深蓝海水加点橙红|藏青和珊瑚色|海底珊瑚礁|海军蓝加橘|橙色珊瑚衬着蓝色大海|海洋橘红|深海搭珊瑚粉|礁石蓝橙|deep sea coral|navy coral|ocean reef|marine blue coral orange|coral reef",
    "有点森林气息的绿|苔绿和松针绿|落叶松深绿|林荫绿|自然一点像树木|深绿苔藓|松柏绿配橄榄色|山林墨绿|woodland green|forest moss|pine trees|dark moss green|evergreen woods",
    "古风青瓷色|国风竹叶青|青花瓷器|传统青釉|水乡的淡青|古典竹林|像瓷器的温润青色|江南中式绿|porcelain glaze|bamboo jade|chinese pottery cyan|celadon glaze|traditional bamboo green",
    "麦子金灿灿的|秋收时的麦穗|金黄色稻谷|金秋收获|谷物熟了的暖黄色|丰收季的金色|麦田里暖暖的金黄|稻田秋色|autumn wheat|golden harvest|ripe grain|fall gold|amber wheat fields",
    "大漠落日|暖橙加点晚霞|傍晚沙丘|橘色夕阳|沙漠霞光|沙色配橙紫|黄昏的暖橘|日落的橙红色|sunset sky|desert orange|sand dunes|peach dusk|orange sundown",
    "旧电影滤镜|泛黄的相片|老照片的颜色|复古感胶卷|年代感褪色|怀旧的电影色|有点老旧的颜色|复古胶片风|vintage film|faded photo|old cinema|retro analogue camera|nostalgia film",
    "红棕土色|像砖块一样的陶红|烧陶的赤褐色|质朴大地色|土红和棕黄|砖瓦色|陶罐的铁锈红|黏土红|terracotta clay|warm brown earth|brick red|rusty red clay|earth tones",
    "暗红丝绒|葡萄酒红|深紫红|复古酒红|红酒的醇厚感|勃艮第那种贵气的红|深红天鹅绒|酒红搭深紫|burgundy red|wine velvet|merlot red|dark maroon|red wine",
    "奶咖色系|摩卡拿铁|奶茶棕和米色|温暖燕麦色|咖啡加牛奶|浅驼和深咖|奶棕色|焦糖拿铁色|mocha cream|coffee brown|milky oat latte|caramel beige|milk tea",
    "宝石色要浓郁|厚重油画感|深邃的宝蓝配祖母绿|高饱和的宝石色|古典油彩|翡翠绿和宝石蓝|浓艳的油画色|浓墨重彩|jewel tones|oil painting|rich emerald green|sapphire blue|gemstone shades",
    "蓝橙撞色|要有橙蓝反差|蓝色和橘色很分明|靛青和琥珀|投影时颜色醒目|蓝橙分得清|冷蓝暖橙对比|亮橙跳出来配靛蓝|indigo amber|orange versus blue|projector contrast|bold blue orange|high contrast",
    "暗背景配荧光|黑底发亮的颜色|霓虹灯效果|夜光绿和亮紫|极光配色|黑背景赛博朋克|夜景发光|夜里的霓虹|neon lights|electric pink|fluorescent on black|dark mode neon|aurora glow",
    "灰底配朱砂|只标红一个类别|黑白里面加一笔红|印泥红配水墨|墨色点红|灰色配局部红|只有重点是红色|红色强调其他全灰|ink and vermilion|one red accent|monochrome red highlight|grey and red|black ink scarlet",
    "全图黑白灰|报纸黑白印刷|纯灰阶区分|无彩色打印|复印时用灰度|全是深浅灰色|灰阶单色|黑白的印刷版|grayscale printing|greyscale only|monochrome print|black and white|photocopy grey",
    "红绿色盲要区分|考虑色觉障碍|色弱也尽量看得清|色盲友好一点|优先看色觉模拟|色觉异常分组|蓝金紫绿分得开|照顾红绿色弱|color blind friendly|colour vision deficiency|colorblind groups|cvd simulation|colourblind contrast",
)
OTHER = (
    "配色好看点", "换一个色板", "保持原来的风格", "色相丰富一些", "颜色浅一点", "色温偏冷", "多色相",
    "高级点", "更清爽一点", "暖色调", "背景用白色", "灰色描边", "柱形图", "两组要有区分",
    "选图", "画出三组差异", "绿色渐变", "换颜色", "对照组是红色", "样本是绿色植物", "秋天与冬天",
    "海洋样本", "绿色藻类", "森林生态调查", "植物样地群落", "比较海水和淡水", "珊瑚群落分析",
    "编辑热图", "原图标注", "计数归一化", "组间检验", "显著性", "输出打印尺寸", "图例放上面",
    "new colors", "another look", "plot data", "neutral background", "rearrange the legend",
    "please compare", "sea water samples", "summer versus autumn", "forest plot", "red and blue groups",
)

# Independent hand-written paraphrases. Never mixed into fitting or vocabulary.
# Each row contains two Chinese briefs and one bilingual/English brief.
PARAPHRASES = (
    ("图里能不能有点玻璃海的清透感", "不要深蓝，改成薄荷叶掉进浅海的感觉", "airy mint and ocean foam please"),
    ("我想看桃粉搭一点香草奶油", "别用酒红，换成甜甜的浅樱粉吧", "can we try pink cupcakes?"),
    ("全图想要有灰蒙蒙的蓝绿色", "想压一压饱和度，像雾里的鼠尾草", "go for dusty blue with sage"),
    ("黄里透绿，像一杯汽水", "把这图配得像青柠果皮那样跳跃点", "a fizzy lemon palette"),
    ("紫色别太重，像春天藤花", "堆叠条想要那种浅浅的薰衣草味儿", "how about soft lilac buds"),
    ("藏青海面上来两笔暖珊瑚", "换成海底礁石旁那种橘和蓝", "ocean navy plus coral accents"),
    ("像雨后的山林，主色用苔绿", "给我的图弄个松针和树荫的颜色", "something woodsy in pine green"),
    ("青白釉那种古典感做得出来吗", "能不能像一套江南竹纹茶具", "Chinese celadon with bamboo"),
    ("田地里的谷子熟透了那样", "主色用金色，想有秋收的感觉", "golden crops in late autumn"),
    ("橘色要有戈壁黄昏的味道", "像夕阳落进沙子里的暖色", "warm sunset over the dunes"),
    ("饱和度退掉一点，有老相册感", "看着像上世纪的电影海报就行", "give it a faded analogue look"),
    ("颜色想接近烧制的红瓦片", "红泥和深棕相间，朴素点", "earthy terracotta pottery"),
    ("调成陈年葡萄酒的暗红好不好", "酒窖里的那种红，带着点紫调", "make this feel like vintage merlot"),
    ("像往浓缩里加了燕麦奶", "我想给这组柱用奶咖和焦糖色", "a creamy mocha latte for this one"),
    ("要有油彩厚厚的感觉，颜色很足", "让翡翠和蓝宝石那种颜色都进来", "rich sapphire and emerald hues"),
    ("想让橙和蓝远看也能拉开", "蓝色画得像靛青，点缀琥珀黄", "indigo versus amber, high contrast"),
    ("夜店那种会发光的感觉", "给黑色底子点几道霓虹亮色", "electric colours over black"),
    ("尽量墨色，只给重点来一抹红", "黑白为主，用红印章色提一下", "ink wash with one vermilion dot"),
    ("这张要交给黑白复印机，层次别丢", "我只打算用不同明度的灰", "grayscale only for the printer"),
    ("红绿色弱的同事也想区分各个组", "希望分类时优先照顾色觉差异", "please consider colour blindness"),
)
NEGATIVE_PROBES = (
    "不要走日落沙漠那条路", "我不喜欢那种奶油粉", "别用霓虹亮色", "酒红我不要",
    "去掉红色印章", "不想用蓝橙撞色", "avoid mint and pale aqua", "no lavender please",
    "给热图做层次聚类", "散点图改成六个分面", "比较秋季和春季的差异表达",
    "图例往右上角挪一点", "箱线图里的异常值别删", "上调红、下调蓝", "尽量高级好看些",
    "换个顺眼的颜色", "我家猫叫薄荷", "分析森林样地的树种丰度", "show the onset of dusk",
    "plot the confidence intervals", "我用白底", "用上次那套就行", "红组蓝组的 P 值算了吗",
    "图里不需要再调颜色", "帮我把珊瑚的种类写在横轴上",
)

_NEG = re.compile(r"不(?:太?喜欢|需要|想|要|用|走|选|考虑|采用|是)|别|去掉|避免|避开|排除|禁用|拒绝|"
                  r"\b(?:avoid|no|not|never|without|except|exclude|don['’]t)\b")
_BOUNDARY = re.compile(r"[;，,。；!！?？\n]+|改(?:成|为|用)|换(?:成|为)|而是|还是用|\b(?:instead|but|rather)\b")
_FIXED = re.compile(r"#[0-9a-f]{6}|(?<![a-z0-9])b(?:0[1-9]|1\d|20)(?![a-z0-9])|"
                    r"(?:上调|下调|低值|高值|正值|负值).{0,5}[红绿橙黄蓝紫青粉]|渐变|\bgradient\b")
_VISUAL = re.compile(r"色|粉|青|紫|蓝|灰|黑|白|红|橙|黄|绿|朱|像|风格|风$|感|调调|来点|想要|"
                     r"palette|colou?r|hue|tone|shade|style|look|like|pink|blue|red|green|yellow|purple")
_SUBJECT = re.compile(r"森林图|forest plot|分组|样本|样地|分析|处理组|丰度|坐标|横轴|纵轴|图例|聚类|"
                      r"表达|显著|置信区间|比较|\b(?:axis|group|samples?|plot|expression)\b")


def _tokens(text):
    # Generic framing words cannot identify a specific style.
    return _features(re.sub(r"的?(?:颜色|配色|感觉|风格|色板)|\b(?:colou?rs?|palette|style)\b", " ", text))


def _parts(text):
    # Do not turn a veto into evidence for a similarly colored alternative.
    wanted, vetoed = [], []
    for part in _BOUNDARY.split(unicodedata.normalize("NFKC", text).casefold()):
        if not part.strip():
            continue
        if _NEG.search(part):
            vetoed.append(_NEG.sub(" ", part))
        else:
            wanted.append(part)
    return " ".join(wanted), vetoed


def _read_styles():
    import yaml
    rows = [p for p in yaml.safe_load(LIBRARY.read_bytes())["palettes"] if p.get("style_code") in CODES]
    rows.sort(key=lambda p: p["style_code"])
    if tuple(row["style_code"] for row in rows) != CODES or len(DESCRIPTIONS) != len(CODES):
        raise ValueError("Expected B01 through B20 exactly once")
    if any(p["kind"] != "categorical" or len(p["colors"]) != 6 for p in rows):
        raise ValueError("Training palettes must be six-color categorical styles")
    return rows


def _samples(styles):
    # Authors specify the color associations. The short request frames are
    # shared across all styles, so no framing phrase indicates a class.
    samples = {}
    def add(phrase, code):
        tokens = _tokens(phrase)
        if tokens and samples.setdefault(tokens, code) != code:
            raise ValueError("Ambiguous training labels for " + phrase)
    for row, descriptions in zip(styles, DESCRIPTIONS):
        terms = [row["label"], row["brief"], *row["keywords"], *descriptions.split("|")]
        for i, term in enumerate(terms):
            add(term, row["style_code"])
            if term.isascii():
                add("please use " + term + " colors", row["style_code"])
            else:
                add("我想要" + term + "的感觉", row["style_code"])
            add(term + "，" + terms[(i + 4) % len(terms)], row["style_code"])
    for phrase in OTHER:
        add(phrase, REJECT)
        add(("use " if phrase.isascii() else "这次我想") + phrase, REJECT)
    return list(samples.items())


def _scores(model, text):
    vector = _vector(_tokens(text), model["weights"])
    if not vector:
        return {}
    return dict(zip(model["labels"], _predict(vector, len(model["labels"]))))


def _rank(model, text):
    positive, vetoes = _parts(text)
    if not positive or _FIXED.search(positive):
        return []
    if not _VISUAL.search(positive):
        tokens = _tokens(positive)
        if _SUBJECT.search(positive) or sum(k in model["weights"] for k in tokens) < .4 * len(tokens):
            return []
    scores = _scores(model, positive)
    if not scores:
        return []
    order = sorted(scores, key=scores.get, reverse=True)
    best, second = order[:2]
    if best == REJECT or scores[best] < MIN_SCORE or scores[best] - scores[second] < MIN_MARGIN:
        return []
    blocked = {REJECT}
    # A monochrome scheme cannot provide an explicit chromatic accent.
    if re.search(r"[红橙黄绿青蓝紫粉]|朱砂|\b(?:red|orange|yellow|green|blue|violet|pink)\b", positive):
        blocked.add("B19")
    for phrase in vetoes:
        negative = _scores(model, phrase)
        blocked.update(k for k, score in negative.items() if score >= .20)
    if best in blocked:
        return []
    return [{"style_code": code, "score": round(scores[code], 5)}
            for code in order if code not in blocked and scores[code] >= .05][:3]


@lru_cache(maxsize=1)
def _read(path, mtime, size):
    model = json.loads(path.read_bytes())
    if model["version"] != VERSION or model["labels"] != [*CODES, REJECT]:
        raise ValueError("Unknown palette model")
    return model


def suggest(text):
    """Rank optional categorical suggestions. Scores are not calibrated probabilities."""
    if not isinstance(text, str) or not text.strip():
        return []
    try:
        info = MODEL.stat()
        return _rank(_read(MODEL, info.st_mtime_ns, info.st_size), text)
    except (OSError, ValueError, IndexError, TypeError, KeyError, AttributeError):
        return []


def _baseline(styles, text):
    # Exact style name or keyword substring, same positive clause handling.
    positive, _ = _parts(text)
    if not positive or _FIXED.search(positive):
        return None
    counts = {p["style_code"]: sum(term in positive for term in [p["label"], *p["keywords"]]) for p in styles}
    best = max(counts, key=counts.get)
    return best if counts[best] else None


def _evaluate(model):
    correct = raw = offered = 0
    for code, phrases in zip(CODES, PARAPHRASES):
        for text in phrases:
            positive, _ = _parts(text)
            predictions = _scores(model, positive)
            raw += bool(predictions) and max(predictions, key=predictions.get) == code
            result = _rank(model, text)
            if result:
                offered += 1
                correct += result[0]["style_code"] == code
    return dict(unfiltered_top1=raw, offered=offered, correct=correct,
                false_offers=sum(bool(_rank(model, q)) for q in NEGATIVE_PROBES))


def train():
    """Fixed-seed multiclass softmax. No vocabulary, fitting or early stopping on probes."""
    styles = _read_styles()
    samples = _samples(styles)
    queries = [(text, code) for code, phrases in zip(CODES, PARAPHRASES) for text in phrases]
    if set(dict(samples)).intersection(_tokens(text) for text, _ in queries):
        raise ValueError("Remove duplicate authored probe from training")
    labels = [*CODES, REJECT]
    counts = Counter(k for tokens, _ in samples for k in tokens)
    weights = {key: [0.] * len(labels) for key, n in counts.items() if n >= 2}
    examples = [(_vector(tokens, weights), labels.index(code)) for tokens, code in samples]
    model = dict(version=VERSION, labels=labels, weights=weights)
    baseline = [_baseline(styles, text) for text, _ in queries]
    report = dict(training=len(samples), training_other=sum(c == REJECT for _, c in samples),
                  paraphrases=len(queries), negative_probes=len(NEGATIVE_PROBES),
                  keyword_correct=sum(tag == query[1] for tag, query in zip(baseline, queries)),
                  keyword_offered=sum(bool(tag) for tag in baseline),
                  keyword_false_offers=sum(bool(_baseline(styles, text)) for text in NEGATIVE_PROBES),
                  rounds=[])
    rng = random.Random(423)
    for epoch in range(1, EPOCHS + 1):
        rng.shuffle(examples)
        for vector, label in examples:
            if not vector:
                continue
            scores = _predict(vector, len(labels))
            rate = .8 / math.sqrt((1 + (epoch - 1) / 4) * len(vector))
            delta = [rate * ((i == label) - p) for i, p in enumerate(scores)]
            for weight in vector:
                for i, d in enumerate(delta):
                    weight[i] += d
        report["rounds"].append(dict(epoch=epoch, **_evaluate(model)))
    model["weights"] = {k: [round(v, 3) for v in row] for k, row in weights.items()}
    report["saved_model"] = _evaluate(model)
    return model, report


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--train", action="store_true", required=True)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    params, report = train()
    raw = json.dumps(params, sort_keys=True, separators=(",", ":")).encode() + b"\n"
    if args.output:
        args.output.write_bytes(raw)
    print(json.dumps(dict(report, model_sha256=hashlib.sha256(raw).hexdigest()), indent=2))
