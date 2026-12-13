#!/usr/bin/env python3
"""Build the bundled seed content from one checked source of truth.

Run from the repository root:

    python -m pip install pypinyin
    python tools/build_seed.py

Pinyin is generated with pypinyin and cross-checked against hand-written
overrides. Traditional characters come from the explicit map below; every
word is reviewed against that map. The output is committed so the app needs no
Python at build time.
"""

from __future__ import annotations

import json
import unicodedata
from pathlib import Path

from pypinyin import Style, pinyin

ROOT = Path(__file__).resolve().parent.parent
SEED = ROOT / "Resources" / "Seed"

TRAD_MAP = {
    "们": "們", "这": "這", "谁": "誰", "么": "麼", "儿": "兒", "妈": "媽",
    "师": "師", "学": "學", "医": "醫", "务": "務", "员": "員", "没": "沒",
    "来": "來", "会": "會", "欢": "歡", "爱": "愛", "听": "聽", "说": "說",
    "读": "讀", "写": "寫", "问": "問", "觉": "覺", "识": "識", "买": "買",
    "卖": "賣", "开": "開", "关": "關", "给": "給", "帮": "幫", "饭": "飯",
    "面": "麵", "鸡": "雞", "苹": "蘋", "鱼": "魚", "钱": "錢", "块": "塊",
    "东": "東", "书": "書", "笔": "筆", "机": "機", "电": "電", "脑": "腦",
    "视": "視", "话": "話", "车": "車", "铁": "鐵", "飞": "飛", "场": "場",
    "银": "銀", "厕": "廁", "间": "間", "门": "門", "时": "時", "钟": "鐘",
    "岁": "歲", "气": "氣", "风": "風", "阳": "陽", "题": "題", "语": "語",
    "国": "國", "长": "長", "旧": "舊", "热": "熱", "远": "遠", "贵": "貴",
    "兴": "興", "乐": "樂", "饿": "餓", "错": "錯", "还": "還", "经": "經",
    "为": "為", "吗": "嗎", "着": "著", "两": "兩", "万": "萬", "几": "幾",
    "个": "個", "张": "張", "谢": "謝", "对": "對", "请": "請", "见": "見",
    "过": "過", "进": "進", "结": "結", "习": "習", "头": "頭", "汉": "漢",
    "现": "現", "点": "點", "疼": "疼", "喂": "喂", "晚": "晚",
    "条": "條", "认": "認", "园": "園", "周": "週", "系": "係",
}

# (hanzi, pos, hsk, defs, pinyin override or None)
# The first twenty IDs are frozen: they shipped in the first build.
WORDS = [
    ("你", "pron", 1, ["you"], "nǐ"),
    ("想", "verb", 1, ["to want", "to think", "to miss"], "xiǎng"),
    ("吃", "verb", 1, ["to eat"], "chī"),
    ("什么", "pron", 1, ["what"], "shénme"),
    ("喝", "verb", 1, ["to drink"], "hē"),
    ("好", "adj", 1, ["good", "well"], "hǎo"),
    ("我", "pron", 1, ["I", "me"], "wǒ"),
    ("是", "verb", 1, ["to be", "yes"], "shì"),
    ("不", "adv", 1, ["not", "no"], "bù"),
    ("谢谢", "verb", 1, ["thank you", "to thank"], "xièxie"),
    ("再见", "verb", 1, ["goodbye"], "zàijiàn"),
    ("面条", "noun", 1, ["noodles"], "miàntiáo"),
    ("水", "noun", 1, ["water"], "shuǐ"),
    ("请问", "phrase", 1, ["may I ask", "excuse me"], "qǐngwèn"),
    ("多少", "pron", 1, ["how many", "how much"], "duōshao"),
    ("米饭", "noun", 1, ["cooked rice"], "mǐfàn"),
    ("茶", "noun", 1, ["tea"], "chá"),
    ("很", "adv", 1, ["very"], "hěn"),
    ("好吃", "adj", 1, ["tasty", "delicious"], "hǎochī"),
    ("一", "num", 1, ["one"], "yī"),
    # People and pronouns
    ("他", "pron", 1, ["he", "him"], "tā"),
    ("她", "pron", 1, ["she", "her"], "tā"),
    ("我们", "pron", 1, ["we", "us"], None),
    ("你们", "pron", 1, ["you (plural)"], None),
    ("他们", "pron", 1, ["they (male or mixed)"], None),
    ("她们", "pron", 1, ["they (female)"], None),
    ("谁", "pron", 1, ["who"], "shéi"),
    ("哪", "pron", 1, ["which"], "nǎ"),
    ("哪儿", "pron", 1, ["where"], None),
    ("这", "pron", 1, ["this"], "zhè"),
    ("那", "pron", 1, ["that"], "nà"),
    ("人", "noun", 1, ["person", "people"], "rén"),
    ("名字", "noun", 1, ["name"], None),
    ("朋友", "noun", 1, ["friend"], None),
    ("妈妈", "noun", 1, ["mother", "mom"], None),
    ("爸爸", "noun", 1, ["father", "dad"], None),
    ("哥哥", "noun", 1, ["older brother"], None),
    ("姐姐", "noun", 1, ["older sister"], None),
    ("弟弟", "noun", 1, ["younger brother"], None),
    ("妹妹", "noun", 1, ["younger sister"], None),
    ("儿子", "noun", 1, ["son"], None),
    ("女儿", "noun", 1, ["daughter"], "nǚ'ér"),
    ("家", "noun", 1, ["home", "family"], "jiā"),
    ("先生", "noun", 1, ["mister", "sir", "husband"], None),
    ("小姐", "noun", 1, ["miss", "young lady"], None),
    ("老师", "noun", 1, ["teacher"], None),
    ("学生", "noun", 1, ["student"], None),
    ("医生", "noun", 1, ["doctor"], None),
    ("服务员", "noun", 1, ["waiter", "attendant"], None),
    # Verbs
    ("有", "verb", 1, ["to have", "there is"], "yǒu"),
    ("没有", "verb", 1, ["to not have", "there is not"], None),
    ("在", "verb", 1, ["to be at", "to exist"], "zài"),
    ("去", "verb", 1, ["to go"], "qù"),
    ("来", "verb", 1, ["to come"], "lái"),
    ("回", "verb", 1, ["to return"], "huí"),
    ("要", "verb", 1, ["to want", "to need"], "yào"),
    ("会", "verb", 1, ["can", "to be able to", "will"], "huì"),
    ("能", "verb", 1, ["can", "to be able to"], "néng"),
    ("可以", "verb", 1, ["can", "may"], None),
    ("喜欢", "verb", 1, ["to like"], None),
    ("爱", "verb", 1, ["to love"], "ài"),
    ("看", "verb", 1, ["to look", "to watch", "to read"], "kàn"),
    ("听", "verb", 1, ["to listen"], "tīng"),
    ("说", "verb", 1, ["to speak", "to say"], "shuō"),
    ("读", "verb", 1, ["to read aloud", "to study"], "dú"),
    ("写", "verb", 1, ["to write"], "xiě"),
    ("学", "verb", 1, ["to learn", "to study"], "xué"),
    ("学习", "verb", 1, ["to study", "to learn"], None),
    ("教", "verb", 1, ["to teach"], "jiāo"),
    ("问", "verb", 1, ["to ask"], "wèn"),
    ("知道", "verb", 1, ["to know"], None),
    ("觉得", "verb", 1, ["to feel", "to think"], "juéde"),
    ("认识", "verb", 1, ["to know (a person)", "to recognize"], "rènshi"),
    ("叫", "verb", 1, ["to be called", "to call"], "jiào"),
    ("姓", "verb", 1, ["surname", "to be surnamed"], "xìng"),
    ("住", "verb", 1, ["to live", "to stay"], "zhù"),
    ("做", "verb", 1, ["to do", "to make"], "zuò"),
    ("买", "verb", 1, ["to buy"], "mǎi"),
    ("卖", "verb", 1, ["to sell"], "mài"),
    ("开", "verb", 1, ["to open", "to drive"], "kāi"),
    ("关", "verb", 1, ["to close", "to turn off"], "guān"),
    ("坐", "verb", 1, ["to sit", "to travel by"], "zuò"),
    ("站", "verb", 1, ["to stand", "station"], "zhàn"),
    ("走", "verb", 1, ["to walk", "to go"], "zǒu"),
    ("跑", "verb", 1, ["to run"], "pǎo"),
    ("等", "verb", 1, ["to wait"], "děng"),
    ("找", "verb", 1, ["to look for"], "zhǎo"),
    ("给", "verb", 1, ["to give", "for"], "gěi"),
    ("帮", "verb", 1, ["to help"], "bāng"),
    ("帮助", "verb", 1, ["to help", "help"], None),
    ("工作", "verb", 1, ["to work", "job"], None),
    ("休息", "verb", 1, ["to rest"], "xiūxi"),
    ("玩", "verb", 1, ["to play", "to have fun"], "wán"),
    ("唱歌", "verb", 1, ["to sing"], None),
    ("跳舞", "verb", 1, ["to dance"], None),
    ("游泳", "verb", 1, ["to swim"], None),
    ("睡觉", "verb", 1, ["to sleep"], "shuìjiào"),
    ("起床", "verb", 1, ["to get up"], None),
    ("吃饭", "verb", 1, ["to eat a meal"], None),
    ("喝水", "verb", 1, ["to drink water"], None),
    ("下雨", "verb", 1, ["to rain"], None),
    ("打电话", "verb", 1, ["to make a phone call"], None),
    ("打", "verb", 1, ["to hit", "to play", "to call"], "dǎ"),
    ("见", "verb", 1, ["to see", "to meet"], "jiàn"),
    ("开始", "verb", 1, ["to begin"], None),
    ("结束", "verb", 1, ["to end"], None),
    ("欢迎", "verb", 1, ["to welcome"], None),
    ("需要", "verb", 1, ["to need"], None),
    ("送", "verb", 1, ["to give", "to see off"], "sòng"),
    ("用", "verb", 1, ["to use"], "yòng"),
    ("过", "verb", 1, ["to pass", "to cross"], "guò"),
    ("到", "verb", 1, ["to arrive"], "dào"),
    ("进", "verb", 1, ["to enter"], "jìn"),
    ("出", "verb", 1, ["to go out"], "chū"),
    ("回家", "verb", 1, ["to go home"], None),
    ("走路", "verb", 1, ["to walk"], None),
    ("小心", "verb", 1, ["to be careful"], None),
    # Food, objects, places, time
    ("咖啡", "noun", 1, ["coffee"], "kāfēi"),
    ("鸡蛋", "noun", 1, ["egg"], "jīdàn"),
    ("牛奶", "noun", 1, ["milk"], "niúnǎi"),
    ("水果", "noun", 1, ["fruit"], "shuǐguǒ"),
    ("苹果", "noun", 1, ["apple"], "píngguǒ"),
    ("西瓜", "noun", 1, ["watermelon"], "xīguā"),
    ("菜", "noun", 1, ["dish", "vegetable"], "cài"),
    ("肉", "noun", 1, ["meat"], "ròu"),
    ("鱼", "noun", 1, ["fish"], "yú"),
    ("饭", "noun", 1, ["meal", "rice"], "fàn"),
    ("早饭", "noun", 1, ["breakfast"], "zǎofàn"),
    ("午饭", "noun", 1, ["lunch"], "wǔfàn"),
    ("晚饭", "noun", 1, ["dinner"], "wǎnfàn"),
    ("钱", "noun", 1, ["money"], "qián"),
    ("块", "measure", 1, ["piece", "yuan (colloquial)"], "kuài"),
    ("元", "measure", 1, ["yuan (currency)"], "yuán"),
    ("东西", "noun", 1, ["thing", "stuff"], "dōngxi"),
    ("衣服", "noun", 1, ["clothes"], "yīfu"),
    ("鞋子", "noun", 1, ["shoes"], "xiézi"),
    ("书", "noun", 1, ["book"], "shū"),
    ("笔", "noun", 1, ["pen"], "bǐ"),
    ("桌子", "noun", 1, ["table"], "zhuōzi"),
    ("椅子", "noun", 1, ["chair"], "yǐzi"),
    ("手机", "noun", 1, ["mobile phone"], "shǒujī"),
    ("电脑", "noun", 1, ["computer"], "diànnǎo"),
    ("电视", "noun", 1, ["television"], "diànshì"),
    ("电影", "noun", 1, ["movie"], "diànyǐng"),
    ("电话", "noun", 1, ["telephone", "phone call"], "diànhuà"),
    ("车", "noun", 1, ["vehicle", "car"], "chē"),
    ("出租车", "noun", 1, ["taxi"], "chūzūchē"),
    ("公交车", "noun", 1, ["bus"], "gōngjiāochē"),
    ("地铁", "noun", 1, ["subway", "metro"], "dìtiě"),
    ("自行车", "noun", 1, ["bicycle"], "zìxíngchē"),
    ("飞机", "noun", 1, ["airplane"], "fēijī"),
    ("火车", "noun", 1, ["train"], "huǒchē"),
    ("火车站", "noun", 1, ["train station"], "huǒchēzhàn"),
    ("机场", "noun", 1, ["airport"], "jīchǎng"),
    ("医院", "noun", 1, ["hospital"], "yīyuàn"),
    ("学校", "noun", 1, ["school"], "xuéxiào"),
    ("商店", "noun", 1, ["shop"], "shāngdiàn"),
    ("饭店", "noun", 1, ["restaurant", "hotel"], "fàndiàn"),
    ("银行", "noun", 1, ["bank"], "yínháng"),
    ("厕所", "noun", 1, ["toilet", "restroom"], "cèsuǒ"),
    ("公园", "noun", 1, ["park"], "gōngyuán"),
    ("房间", "noun", 1, ["room"], "fángjiān"),
    ("房子", "noun", 1, ["house"], "fángzi"),
    ("路", "noun", 1, ["road", "way"], "lù"),
    ("路上", "noun", 1, ["on the way"], "lùshang"),
    ("门", "noun", 1, ["door", "gate"], "mén"),
    ("时间", "noun", 1, ["time"], "shíjiān"),
    ("时候", "noun", 1, ["time", "moment"], "shíhou"),
    ("分钟", "noun", 1, ["minute"], "fēnzhōng"),
    ("点", "noun", 1, ["o'clock", "point"], "diǎn"),
    ("小时", "noun", 1, ["hour"], "xiǎoshí"),
    ("天", "noun", 1, ["day", "sky"], "tiān"),
    ("星期", "noun", 1, ["week"], "xīngqī"),
    ("周末", "noun", 1, ["weekend"], "zhōumò"),
    ("月", "noun", 1, ["month", "moon"], "yuè"),
    ("年", "noun", 1, ["year"], "nián"),
    ("岁", "noun", 1, ["years of age"], "suì"),
    ("生日", "noun", 1, ["birthday"], "shēngrì"),
    ("天气", "noun", 1, ["weather"], "tiānqì"),
    ("雨", "noun", 1, ["rain"], "yǔ"),
    ("风", "noun", 1, ["wind"], "fēng"),
    ("雪", "noun", 1, ["snow"], "xuě"),
    ("太阳", "noun", 1, ["sun"], "tàiyáng"),
    ("问题", "noun", 1, ["question", "problem"], "wèntí"),
    ("汉语", "noun", 1, ["Chinese language"], "Hànyǔ"),
    ("英语", "noun", 1, ["English language"], "Yīngyǔ"),
    ("头疼", "verb", 1, ["headache", "to have a headache"], "tóuténg"),
    ("口", "measure", 1, ["mouth", "people (in a family)"], "kǒu"),
    # Adjectives and adverbs
    ("大", "adj", 1, ["big"], "dà"),
    ("小", "adj", 1, ["small"], "xiǎo"),
    ("多", "adj", 1, ["many", "much"], "duō"),
    ("少", "adj", 1, ["few", "little"], "shǎo"),
    ("高", "adj", 1, ["tall", "high"], "gāo"),
    ("矮", "adj", 1, ["short (height)"], "ǎi"),
    ("长", "adj", 1, ["long"], "cháng"),
    ("短", "adj", 1, ["short (length)"], "duǎn"),
    ("新", "adj", 1, ["new"], "xīn"),
    ("旧", "adj", 1, ["old (objects)"], "jiù"),
    ("快", "adj", 1, ["fast"], "kuài"),
    ("慢", "adj", 1, ["slow"], "màn"),
    ("热", "adj", 1, ["hot"], "rè"),
    ("冷", "adj", 1, ["cold"], "lěng"),
    ("远", "adj", 1, ["far"], "yuǎn"),
    ("近", "adj", 1, ["near"], "jìn"),
    ("贵", "adj", 1, ["expensive"], "guì"),
    ("便宜", "adj", 1, ["cheap"], "piányi"),
    ("好看", "adj", 1, ["good-looking"], "hǎokàn"),
    ("高兴", "adj", 1, ["happy", "glad"], "gāoxìng"),
    ("快乐", "adj", 1, ["happy"], "kuàilè"),
    ("忙", "adj", 1, ["busy"], "máng"),
    ("累", "adj", 1, ["tired"], "lèi"),
    ("饿", "adj", 1, ["hungry"], "è"),
    ("渴", "adj", 1, ["thirsty"], "kě"),
    ("对", "adj", 1, ["correct", "right"], "duì"),
    ("错", "adj", 1, ["wrong"], "cuò"),
    ("不错", "adj", 1, ["not bad", "pretty good"], "bùcuò"),
    ("真", "adv", 1, ["really", "true"], "zhēn"),
    ("太", "adv", 1, ["too", "excessively"], "tài"),
    ("非常", "adv", 1, ["very", "extremely"], "fēicháng"),
    ("有点", "adv", 1, ["a little", "somewhat"], "yǒudiǎn"),
    ("都", "adv", 1, ["all", "both"], "dōu"),
    ("也", "adv", 1, ["also", "too"], "yě"),
    ("还", "adv", 1, ["still", "also"], "hái"),
    ("再", "adv", 1, ["again", "then"], "zài"),
    ("就", "adv", 1, ["then", "just"], "jiù"),
    ("只", "adv", 1, ["only"], "zhǐ"),
    ("一起", "adv", 1, ["together"], "yīqǐ"),
    ("一直", "adv", 1, ["straight", "continuously"], "yīzhí"),
    ("已经", "adv", 1, ["already"], "yǐjīng"),
    ("正在", "adv", 1, ["in the middle of"], "zhèngzài"),
    ("一下", "adv", 1, ["a little while", "once"], "yīxià"),
    ("和", "conj", 1, ["and", "with"], "hé"),
    ("跟", "conj", 1, ["with", "and"], "gēn"),
    ("因为", "conj", 1, ["because"], "yīnwèi"),
    ("所以", "conj", 1, ["so", "therefore"], "suǒyǐ"),
    ("但是", "conj", 1, ["but"], "dànshì"),
    ("如果", "conj", 1, ["if"], "rúguǒ"),
    ("吗", "particle", 1, ["question particle"], "ma"),
    ("呢", "particle", 1, ["question particle", "and you?"], "ne"),
    ("吧", "particle", 1, ["suggestion particle"], "ba"),
    ("啊", "particle", 1, ["exclamation particle"], "a"),
    ("的", "particle", 1, ["possessive particle"], "de"),
    ("了", "particle", 1, ["completed-action particle"], "le"),
    ("着", "particle", 1, ["ongoing-state particle"], "zhe"),
    ("得", "particle", 1, ["degree particle"], "de"),
    ("地", "particle", 1, ["adverbial particle"], "de"),
    # Numbers and measure words
    ("二", "num", 1, ["two"], "èr"),
    ("两", "num", 1, ["two (with measure words)"], "liǎng"),
    ("三", "num", 1, ["three"], "sān"),
    ("四", "num", 1, ["four"], "sì"),
    ("五", "num", 1, ["five"], "wǔ"),
    ("六", "num", 1, ["six"], "liù"),
    ("七", "num", 1, ["seven"], "qī"),
    ("八", "num", 1, ["eight"], "bā"),
    ("九", "num", 1, ["nine"], "jiǔ"),
    ("十", "num", 1, ["ten"], "shí"),
    ("二十", "num", 1, ["twenty"], "èrshí"),
    ("百", "num", 1, ["hundred"], "bǎi"),
    ("千", "num", 1, ["thousand"], "qiān"),
    ("万", "num", 1, ["ten thousand"], "wàn"),
    ("零", "num", 1, ["zero"], "líng"),
    ("几", "pron", 1, ["how many", "several"], "jǐ"),
    ("个", "measure", 1, ["general measure word"], "gè"),
    ("本", "measure", 1, ["measure word for books"], "běn"),
    ("张", "measure", 1, ["measure word for flat things"], "zhāng"),
    # Phrases and time words
    ("你好", "phrase", 1, ["hello"], "nǐhǎo"),
    ("您好", "phrase", 1, ["hello (polite)"], "nínhǎo"),
    ("不客气", "phrase", 1, ["you're welcome"], "bùkèqi"),
    ("对不起", "phrase", 1, ["sorry"], "duìbuqǐ"),
    ("没关系", "phrase", 1, ["it's okay", "never mind"], "méiguānxi"),
    ("请", "verb", 1, ["please", "to invite"], "qǐng"),
    ("早上好", "phrase", 1, ["good morning"], "zǎoshanghǎo"),
    ("晚安", "phrase", 1, ["good night"], "wǎn'ān"),
    ("生日快乐", "phrase", 1, ["happy birthday"], "shēngrìkuàilè"),
    ("好的", "phrase", 1, ["okay", "all right"], "hǎode"),
    ("不用", "phrase", 1, ["no need"], "bùyòng"),
    ("往", "verb", 1, ["towards", "to go"], "wǎng"),
    ("前", "noun", 1, ["front", "ahead"], "qián"),
    ("上", "noun", 1, ["up", "on"], "shàng"),
    ("下", "noun", 1, ["down", "under"], "xià"),
    ("现在", "noun", 1, ["now"], "xiànzài"),
    ("今天", "noun", 1, ["today"], "jīntiān"),
    ("明天", "noun", 1, ["tomorrow"], "míngtiān"),
    ("昨天", "noun", 1, ["yesterday"], "zuótiān"),
    ("怎么", "pron", 1, ["how", "why"], "zěnme"),
    ("喂", "phrase", 1, ["hello (on the phone)"], "wèi"),
    ("晚上", "noun", 1, ["evening", "night"], "wǎnshang"),
]

PROPER = [
    ("小明", "Ming (a common nickname)", "Xiǎomíng"),
    ("王", "Wang (surname)", "Wáng"),
    ("李", "Li (surname)", "Lǐ"),
    ("中国", "China", "Zhōngguó"),
    ("美国", "United States", "Měiguó"),
    ("北京", "Beijing", "Běijīng"),
]

CLIPS = [
    {
        "id": "clip_0001", "title": "Ordering noodles", "topic": "food", "level": 1,
        "lines": [
            ("你想吃什么？", "What do you want to eat?"),
            ("我要面条。", "I want noodles."),
            ("你要喝水吗？", "Do you want water?"),
            ("好的，谢谢。", "Okay, thanks."),
        ],
    },
    {
        "id": "clip_0002", "title": "Saying hello", "topic": "greetings", "level": 1,
        "lines": [
            ("你好！", "Hello!"),
            ("你好！你叫什么名字？", "Hello! What is your name?"),
            ("我叫小明。", "My name is Xiaoming."),
            ("很高兴认识你。", "Nice to meet you."),
        ],
    },
    {
        "id": "clip_0003", "title": "Telling the time", "topic": "daily", "level": 1,
        "lines": [
            ("现在几点？", "What time is it now?"),
            ("现在三点。", "It is three o'clock."),
            ("我们四点去吃饭，好吗？", "Let's eat at four, okay?"),
            ("好啊！", "Sure!"),
        ],
    },
    {
        "id": "clip_0004", "title": "At the market", "topic": "shopping", "level": 1,
        "lines": [
            ("苹果多少钱？", "How much are the apples?"),
            ("五块钱。", "Five yuan."),
            ("太贵了！", "Too expensive!"),
            ("那给你四块。", "Then I'll give you four yuan."),
        ],
    },
    {
        "id": "clip_0005", "title": "The weather", "topic": "weather", "level": 1,
        "lines": [
            ("今天天气很好。", "The weather is nice today."),
            ("明天会下雨吗？", "Will it rain tomorrow?"),
            ("不会，明天很热。", "No, tomorrow will be hot."),
            ("那我们去公园吧。", "Then let's go to the park."),
        ],
    },
    {
        "id": "clip_0006", "title": "My family", "topic": "family", "level": 1,
        "lines": [
            ("你家有几口人？", "How many people are in your family?"),
            ("我家有四口人。", "There are four people in my family."),
            ("这是我的妈妈。", "This is my mother."),
            ("她很好。", "She is very kind."),
        ],
    },
    {
        "id": "clip_0007", "title": "At school", "topic": "study", "level": 1,
        "lines": [
            ("你是学生吗？", "Are you a student?"),
            ("是，我学汉语。", "Yes, I study Chinese."),
            ("你的老师是谁？", "Who is your teacher?"),
            ("王老师很好。", "Teacher Wang is very good."),
        ],
    },
    {
        "id": "clip_0008", "title": "Asking the way", "topic": "travel", "level": 1,
        "lines": [
            ("请问，去火车站怎么走？", "Excuse me, how do I get to the train station?"),
            ("一直往前走。", "Go straight ahead."),
            ("远不远？", "Is it far?"),
            ("不远，走路十分钟。", "Not far, ten minutes on foot."),
        ],
    },
    {
        "id": "clip_0009", "title": "Feeling unwell", "topic": "health", "level": 1,
        "lines": [
            ("你怎么了？", "What's wrong?"),
            ("我头疼，有点累。", "I have a headache and feel a bit tired."),
            ("你要休息。", "You should rest."),
            ("好的，我去医院。", "Okay, I'll go to the hospital."),
        ],
    },
    {
        "id": "clip_0010", "title": "A phone call", "topic": "daily", "level": 1,
        "lines": [
            ("喂，你好。", "Hello?"),
            ("请问李老师在吗？", "Is Teacher Li there?"),
            ("他不在，请晚上再打。", "He's not here; please call again in the evening."),
            ("好的，谢谢。", "Okay, thanks."),
        ],
    },
    {
        "id": "clip_0011", "title": "Weekend plans", "topic": "leisure", "level": 1,
        "lines": [
            ("周末你想做什么？", "What do you want to do this weekend?"),
            ("我想看电影。", "I want to watch a movie."),
            ("我们一起去吧。", "Let's go together."),
            ("太好了！", "That's great!"),
        ],
    },
    {
        "id": "clip_0012", "title": "A birthday", "topic": "culture", "level": 1,
        "lines": [
            ("生日快乐！", "Happy birthday!"),
            ("谢谢！今天是我的生日。", "Thanks! Today is my birthday."),
            ("你几岁了？", "How old are you?"),
            ("我二十岁。", "I'm twenty."),
        ],
    },
    {
        "id": "clip_0013", "title": "At the restaurant", "topic": "food", "level": 1,
        "lines": [
            ("服务员，我要米饭。", "Waiter, I'd like rice."),
            ("好，请等一下。", "Okay, please wait a moment."),
            ("你的茶。", "Your tea."),
            ("谢谢。", "Thank you."),
        ],
    },
    {
        "id": "clip_0014", "title": "Saying goodbye", "topic": "greetings", "level": 1,
        "lines": [
            ("我要回家了。", "I'm going home."),
            ("再见！明天见。", "Goodbye! See you tomorrow."),
            ("路上小心。", "Take care on the way."),
            ("谢谢，再见。", "Thanks, goodbye."),
        ],
    },
]

ROLEPLAYS = [
    {
        "id": "rp_restaurant_1", "title": "Order noodles", "level": 1, "start": "n1",
        "nodes": {
            "n1": {
                "npc": {"hanzi": "你好！你想吃什么？", "pinyin": "Nǐ hǎo! Nǐ xiǎng chī shénme?", "en": "Hi! What would you like?"},
                "expect": [{"id": "e1", "accept": ["我想吃面条", "我要面条", "面条"], "next": "n2"}],
                "hints": ["说：我想吃面条", "说：面条"], "fallbackNext": "n1",
            },
            "n2": {
                "npc": {"hanzi": "好的。你要喝水吗？", "pinyin": "Hǎo de. Nǐ yào hē shuǐ ma?", "en": "Okay. Would you like water?"},
                "expect": [{"id": "e2", "accept": ["我要水", "喝水", "要水", "好的"], "next": "n3"}],
                "hints": ["说：我要水", "说：好的"], "fallbackNext": "n2",
            },
            "n3": {
                "npc": {"hanzi": "好，请等一下。", "pinyin": "Hǎo, qǐng děng yīxià.", "en": "Okay, please wait a moment."},
                "expect": [], "hints": [], "fallbackNext": "n3",
            },
        },
    },
    {
        "id": "rp_greeting_1", "title": "Meet a new friend", "level": 1, "start": "n1",
        "nodes": {
            "n1": {
                "npc": {"hanzi": "你好！你叫什么名字？", "pinyin": "Nǐ hǎo! Nǐ jiào shénme míngzi?", "en": "Hello! What's your name?"},
                "expect": [{"id": "e1", "accept": ["我叫小明", "我叫李明", "小明"], "next": "n2"}],
                "hints": ["说：我叫小明", "说：小明"], "fallbackNext": "n1",
            },
            "n2": {
                "npc": {"hanzi": "很高兴认识你！", "pinyin": "Hěn gāoxìng rènshi nǐ!", "en": "Nice to meet you!"},
                "expect": [{"id": "e2", "accept": ["我也很高兴", "很高兴认识你", "我也是"], "next": "n3"}],
                "hints": ["说：我也很高兴", "说：很高兴认识你"], "fallbackNext": "n2",
            },
            "n3": {
                "npc": {"hanzi": "我们一起去喝茶吧。", "pinyin": "Wǒmen yīqǐ qù hē chá ba.", "en": "Let's go drink tea together."},
                "expect": [], "hints": [], "fallbackNext": "n3",
            },
        },
    },
    {
        "id": "rp_market_1", "title": "Buy apples", "level": 1, "start": "n1",
        "nodes": {
            "n1": {
                "npc": {"hanzi": "你好！你要买什么？", "pinyin": "Nǐ hǎo! Nǐ yào mǎi shénme?", "en": "Hello! What would you like to buy?"},
                "expect": [{"id": "e1", "accept": ["苹果", "我要苹果", "买苹果"], "next": "n2"}],
                "hints": ["说：我要苹果", "说：苹果"], "fallbackNext": "n1",
            },
            "n2": {
                "npc": {"hanzi": "五块钱。", "pinyin": "Wǔ kuài qián.", "en": "Five yuan."},
                "expect": [{"id": "e2", "accept": ["太贵了", "便宜一点", "四块"], "next": "n3"}],
                "hints": ["说：太贵了", "说：便宜一点"], "fallbackNext": "n2",
            },
            "n3": {
                "npc": {"hanzi": "好吧，四块。", "pinyin": "Hǎo ba, sì kuài.", "en": "All right, four yuan."},
                "expect": [], "hints": [], "fallbackNext": "n3",
            },
        },
    },
    {
        "id": "rp_directions_1", "title": "Ask the way", "level": 1, "start": "n1",
        "nodes": {
            "n1": {
                "npc": {"hanzi": "你好！你要去哪里？", "pinyin": "Nǐ hǎo! Nǐ yào qù nǎlǐ?", "en": "Hello! Where are you going?"},
                "expect": [{"id": "e1", "accept": ["火车站", "我要去火车站", "去火车站"], "next": "n2"}],
                "hints": ["说：我要去火车站", "说：火车站"], "fallbackNext": "n1",
            },
            "n2": {
                "npc": {"hanzi": "一直往前走。", "pinyin": "Yīzhí wǎng qián zǒu.", "en": "Go straight ahead."},
                "expect": [{"id": "e2", "accept": ["远不远", "远吗", "谢谢"], "next": "n3"}],
                "hints": ["说：远不远？", "说：谢谢"], "fallbackNext": "n2",
            },
            "n3": {
                "npc": {"hanzi": "不远，走路十分钟。", "pinyin": "Bù yuǎn, zǒulù shí fēnzhōng.", "en": "Not far, ten minutes on foot."},
                "expect": [], "hints": [], "fallbackNext": "n3",
            },
        },
    },
]

TONE_PAIRS = [
    {"id": "tp_ma", "kind": "minimalPair", "title": "mā má mǎ mà", "items": [
        {"hanzi": "妈", "pinyin": "mā", "tone": 1, "en": "mother"},
        {"hanzi": "麻", "pinyin": "má", "tone": 2, "en": "hemp"},
        {"hanzi": "马", "pinyin": "mǎ", "tone": 3, "en": "horse"},
        {"hanzi": "骂", "pinyin": "mà", "tone": 4, "en": "to scold"},
    ], "note": "Keep the vowel the same; only the pitch moves."},
    {"id": "tp_shi", "kind": "minimalPair", "title": "shī shí shǐ shì", "items": [
        {"hanzi": "诗", "pinyin": "shī", "tone": 1, "en": "poem"},
        {"hanzi": "十", "pinyin": "shí", "tone": 2, "en": "ten"},
        {"hanzi": "史", "pinyin": "shǐ", "tone": 3, "en": "history"},
        {"hanzi": "是", "pinyin": "shì", "tone": 4, "en": "to be"},
    ], "note": "The retroflex sh is the same in all four."},
    {"id": "tp_ba", "kind": "minimalPair", "title": "bā bá bǎ bà", "items": [
        {"hanzi": "八", "pinyin": "bā", "tone": 1, "en": "eight"},
        {"hanzi": "拔", "pinyin": "bá", "tone": 2, "en": "to pull"},
        {"hanzi": "把", "pinyin": "bǎ", "tone": 3, "en": "to hold"},
        {"hanzi": "爸", "pinyin": "bà", "tone": 4, "en": "father"},
    ], "note": "The 3rd tone dips low before it rises."},
    {"id": "tp_zhu", "kind": "minimalPair", "title": "zhū zhú zhǔ zhù", "items": [
        {"hanzi": "猪", "pinyin": "zhū", "tone": 1, "en": "pig"},
        {"hanzi": "竹", "pinyin": "zhú", "tone": 2, "en": "bamboo"},
        {"hanzi": "主", "pinyin": "zhǔ", "tone": 3, "en": "host"},
        {"hanzi": "住", "pinyin": "zhù", "tone": 4, "en": "to live"},
    ], "note": "Keep the tongue in the same place for all four."},
    {"id": "tp_yi", "kind": "minimalPair", "title": "yī yí yǐ yì", "items": [
        {"hanzi": "一", "pinyin": "yī", "tone": 1, "en": "one"},
        {"hanzi": "姨", "pinyin": "yí", "tone": 2, "en": "aunt"},
        {"hanzi": "椅", "pinyin": "yǐ", "tone": 3, "en": "chair"},
        {"hanzi": "意", "pinyin": "yì", "tone": 4, "en": "meaning"},
    ], "note": "The vowel is the same; listen for the direction."},
    {"id": "tp_11", "kind": "tonePair", "title": "Tone 1 + 1", "items": [
        {"hanzi": "妈妈", "pinyin": "mā ma", "tone": 1, "en": "mother"},
        {"hanzi": "今天", "pinyin": "jīn tiān", "tone": 1, "en": "today"},
    ], "note": "Two high level tones. Keep both steady."},
    {"id": "tp_12", "kind": "tonePair", "title": "Tone 1 + 2", "items": [
        {"hanzi": "中国", "pinyin": "Zhōng guó", "tone": 1, "en": "China"},
        {"hanzi": "当然", "pinyin": "dāng rán", "tone": 1, "en": "of course"},
    ], "note": "High and level, then rise."},
    {"id": "tp_13", "kind": "tonePair", "title": "Tone 1 + 3", "items": [
        {"hanzi": "身体", "pinyin": "shēn tǐ", "tone": 1, "en": "body"},
        {"hanzi": "喝水", "pinyin": "hē shuǐ", "tone": 1, "en": "to drink water"},
    ], "note": "After a high tone, the 3rd tone still dips low."},
    {"id": "tp_14", "kind": "tonePair", "title": "Tone 1 + 4", "items": [
        {"hanzi": "吃饭", "pinyin": "chī fàn", "tone": 1, "en": "to eat a meal"},
        {"hanzi": "超市", "pinyin": "chāo shì", "tone": 1, "en": "supermarket"},
    ], "note": "Let the second syllable fall firmly."},
    {"id": "tp_21", "kind": "tonePair", "title": "Tone 2 + 1", "items": [
        {"hanzi": "明天", "pinyin": "míng tiān", "tone": 2, "en": "tomorrow"},
        {"hanzi": "时间", "pinyin": "shí jiān", "tone": 2, "en": "time"},
    ], "note": "Rise on the first syllable, then stay high."},
    {"id": "tp_22", "kind": "tonePair", "title": "Tone 2 + 2", "items": [
        {"hanzi": "学习", "pinyin": "xué xí", "tone": 2, "en": "to study"},
        {"hanzi": "银行", "pinyin": "yín háng", "tone": 2, "en": "bank"},
    ], "note": "Two rises. Do not let the first one fall."},
    {"id": "tp_23", "kind": "tonePair", "title": "Tone 2 + 3", "items": [
        {"hanzi": "牛奶", "pinyin": "niú nǎi", "tone": 2, "en": "milk"},
        {"hanzi": "苹果", "pinyin": "píng guǒ", "tone": 2, "en": "apple"},
    ], "note": "Rise, then dip low."},
    {"id": "tp_24", "kind": "tonePair", "title": "Tone 2 + 4", "items": [
        {"hanzi": "时候", "pinyin": "shí hou", "tone": 2, "en": "time, moment"},
        {"hanzi": "白菜", "pinyin": "bái cài", "tone": 2, "en": "cabbage"},
    ], "note": "The neutral 候 is short and light."},
    {"id": "tp_31", "kind": "tonePair", "title": "Tone 3 + 1", "items": [
        {"hanzi": "老师", "pinyin": "lǎo shī", "tone": 3, "en": "teacher"},
        {"hanzi": "北京", "pinyin": "Běi jīng", "tone": 3, "en": "Beijing"},
    ], "note": "Dip low, then a high level tone."},
    {"id": "tp_32", "kind": "tonePair", "title": "Tone 3 + 2", "items": [
        {"hanzi": "美国", "pinyin": "Měi guó", "tone": 3, "en": "United States"},
        {"hanzi": "小时", "pinyin": "xiǎo shí", "tone": 3, "en": "hour"},
    ], "note": "Dip, then rise."},
    {"id": "tp_33", "kind": "tonePair", "title": "Tone 3 + 3", "items": [
        {"hanzi": "你好", "pinyin": "nǐ hǎo", "tone": 3, "en": "hello"},
        {"hanzi": "水果", "pinyin": "shuǐ guǒ", "tone": 3, "en": "fruit"},
    ], "note": "Sandhi: the first 3rd tone sounds like a 2nd (ní hǎo)."},
    {"id": "tp_34", "kind": "tonePair", "title": "Tone 3 + 4", "items": [
        {"hanzi": "考试", "pinyin": "kǎo shì", "tone": 3, "en": "exam"},
        {"hanzi": "米饭", "pinyin": "mǐ fàn", "tone": 3, "en": "cooked rice"},
    ], "note": "Dip low, then fall from high."},
    {"id": "tp_41", "kind": "tonePair", "title": "Tone 4 + 1", "items": [
        {"hanzi": "再见", "pinyin": "zài jiàn", "tone": 4, "en": "goodbye"},
        {"hanzi": "出租车", "pinyin": "chū zū chē", "tone": 4, "en": "taxi"},
    ], "note": "A firm fall, then a high level tone."},
    {"id": "tp_42", "kind": "tonePair", "title": "Tone 4 + 2", "items": [
        {"hanzi": "去年", "pinyin": "qù nián", "tone": 4, "en": "last year"},
        {"hanzi": "日期", "pinyin": "rì qī", "tone": 4, "en": "date"},
    ], "note": "Fall, then rise."},
    {"id": "tp_43", "kind": "tonePair", "title": "Tone 4 + 3", "items": [
        {"hanzi": "电影", "pinyin": "diàn yǐng", "tone": 4, "en": "movie"},
        {"hanzi": "报纸", "pinyin": "bào zhǐ", "tone": 4, "en": "newspaper"},
    ], "note": "Fall, then dip low."},
    {"id": "tp_44", "kind": "tonePair", "title": "Tone 4 + 4", "items": [
        {"hanzi": "现在", "pinyin": "xiàn zài", "tone": 4, "en": "now"},
        {"hanzi": "电话", "pinyin": "diàn huà", "tone": 4, "en": "telephone"},
    ], "note": "Two firm falls. Keep them separate."},
]

LESSONS = {
    "unit": {"id": "u1", "idx": 0, "title": "First conversations", "level": 1},
    "lessons": [
        {
            "id": "u1_l1", "unitId": "u1", "idx": 0, "title": "Hello & goodbye", "minutes": 6,
            "steps": [
                {"type": "watch", "clipId": "clip_0002"},
                {"type": "chunkCard", "lemmaIds": ["你好"], "chunk": {
                    "hanzi": "你好", "pinyin": "nǐ hǎo", "en": "hello",
                    "note": "Two 3rd tones: the first sounds like 2nd (ní hǎo)."}},
                {"type": "listenMatch", "audioText": "你好", "options": ["hello", "thank you", "goodbye"], "answer": 0},
                {"type": "toneDiscrim", "pairId": "tp_ma"},
                {"type": "speakRepeat", "text": "你好", "pinyin": "nǐ hǎo"},
                {"type": "buildSentence", "tiles": ["你", "好", "吗"], "answer": ["你", "好", "吗"]},
                {"type": "recap"},
            ],
        },
        {
            "id": "u1_l2", "unitId": "u1", "idx": 1, "title": "Ordering food", "minutes": 6,
            "steps": [
                {"type": "watch", "clipId": "clip_0001"},
                {"type": "chunkCard", "lemmaIds": ["面条"], "chunk": {
                    "hanzi": "面条", "pinyin": "miàntiáo", "en": "noodles",
                    "note": "面条 is one word. Say both syllables with a clear tone."}},
                {"type": "listenMatch", "audioText": "你要喝水吗？",
                 "options": ["Do you want water?", "Do you want noodles?", "What do you want to eat?"], "answer": 0},
                {"type": "toneDiscrim", "pairId": "tp_shi"},
                {"type": "speakRepeat", "text": "我要面条", "pinyin": "wǒ yào miàntiáo"},
                {"type": "buildSentence", "tiles": ["我", "想", "吃", "面条"], "answer": ["我", "想", "吃", "面条"]},
                {"type": "recap"},
            ],
        },
        {
            "id": "u1_l3", "unitId": "u1", "idx": 2, "title": "Numbers and money", "minutes": 6,
            "steps": [
                {"type": "watch", "clipId": "clip_0004"},
                {"type": "chunkCard", "lemmaIds": ["多少"], "chunk": {
                    "hanzi": "多少", "pinyin": "duōshao", "en": "how many / how much",
                    "note": "多少 is the general question for amounts."}},
                {"type": "listenMatch", "audioText": "五块钱",
                 "options": ["Five yuan", "Four yuan", "Ten yuan"], "answer": 0},
                {"type": "toneDiscrim", "pairId": "tp_zhu"},
                {"type": "speakRepeat", "text": "苹果多少钱", "pinyin": "píngguǒ duōshao qián"},
                {"type": "buildSentence", "tiles": ["苹果", "多少", "钱"], "answer": ["苹果", "多少", "钱"]},
                {"type": "recap"},
            ],
        },
    ],
}

AI_DEFAULTS = {
    "consentTextVersion": 1,
    "providers": {
        "anthropic": {
            "recommendedFast": "claude-haiku-5-5",
            "recommendedStrong": "claude-sonnet-5-5",
            "helpURL": "https://platform.claude.com/docs/en/api/getting-started",
            "consoleURL": "https://console.anthropic.com/settings/keys",
            "notes": "The API usage is billed by Anthropic. Resolve the model list at setup time.",
        },
        "openAICompatible": {
            "recommendedFast": "gpt-6.1-terra",
            "recommendedStrong": "gpt-6.2-sol",
            "helpURL": "https://platform.openai.com/docs/api-reference",
            "consoleURL": "https://platform.openai.com/api-keys",
            "notes": "Works with OpenAI and compatible providers. Enter the provider's base URL.",
            "defaultBaseURL": "https://api.openai.com",
        },
        "gemini": {
            "recommendedFast": "gemini-3.8-flash",
            "recommendedStrong": "gemini-3.1-pro-preview",
            "helpURL": "https://ai.google.dev/gemini-api/docs",
            "consoleURL": "https://aistudio.google.com/apikey",
            "notes": "Google may offer a free tier with rate limits. Check the current data-use terms.",
        },
    },
}


# ---------------------------------------------------------------------------
# Helpers


def traditional(text: str) -> str:
    return "".join(TRAD_MAP.get(character, character) for character in text)


def pinyin_parts(word: str):
    result = pinyin(word, style=Style.TONE, heteronym=False, errors="default")
    tones = pinyin(word, style=Style.TONE3, neutral_tone_with_five=True, heteronym=False, errors="default")
    syllables = [part[0] for part in result]
    numbered = [part[0] for part in tones]
    return syllables, numbered


def display_pinyin(word: str, override):
    if override:
        return override
    syllables, _ = pinyin_parts(word)
    output = ""
    for index, syllable in enumerate(syllables):
        if index > 0 and syllable[:1].lower() in {"a", "e", "o"}:
            output += "'"
        output += syllable
    return output


def numeric_pinyin(word: str):
    _, numbered = pinyin_parts(word)
    return " ".join(numbered)


def is_punctuation(character: str) -> bool:
    if not character:
        return True
    if len(character) > 1:
        return all(is_punctuation(part) for part in character)
    if character.isspace():
        return True
    category = unicodedata.category(character)
    if category[0] in {"P", "S", "Z"}:
        return True
    return character in "，。！？、；：“”‘’《》（）【】…—"


def build_lemmas():
    lemmas = []
    for index, (hanzi, pos, hsk, defs, pinyin_override) in enumerate(WORDS):
        lemma_id = 1001 + index
        lemmas.append({
            "id": lemma_id,
            "hanzi": hanzi,
            "hanziTrad": traditional(hanzi),
            "pinyin": display_pinyin(hanzi, pinyin_override),
            "pinyinNum": numeric_pinyin(hanzi),
            "pos": pos,
            "hsk": hsk,
            "freq": 3 + index,
            "defs": defs,
            "isProper": False,
        })
    for index, (hanzi, definition, pinyin_override) in enumerate(PROPER):
        lemmas.append({
            "id": 1901 + index,
            "hanzi": hanzi,
            "hanziTrad": traditional(hanzi),
            "pinyin": pinyin_override,
            "pinyinNum": numeric_pinyin(hanzi),
            "pos": "proper",
            "hsk": 1,
            "freq": 800 + index,
            "defs": [definition],
            "isProper": True,
        })
    return lemmas


def segment(text: str, lexicon, max_length: int):
    tokens = []
    index = 0
    characters = list(text)
    while index < len(characters):
        character = characters[index]
        if is_punctuation(character):
            tokens.append(character)
            index += 1
            continue
        match = None
        for length in range(min(max_length, len(characters) - index), 0, -1):
            candidate = "".join(characters[index:index + length])
            if candidate in lexicon:
                match = candidate
                break
        if match is None:
            raise ValueError(f"Cannot segment {character!r} in {text!r}")
        tokens.append(match)
        index += len(match)
    return tokens


def build_clips(lemma_by_hanzi, max_word_length):
    clips = []
    for spec in CLIPS:
        lines = []
        clock = 300
        for line_index, (hanzi, english) in enumerate(spec["lines"]):
            tokens = segment(hanzi, lemma_by_hanzi, max_word_length)
            token_objects = []
            pinyin_words = []
            start = clock
            for surface in tokens:
                punctuation = is_punctuation(surface)
                duration = 90 if punctuation else max(360, 90 * len(surface) + 120)
                lemma = None if punctuation else lemma_by_hanzi.get(surface)
                if not punctuation and lemma is None:
                    raise ValueError(f"No lemma for {surface!r} in {hanzi!r}")
                token_objects.append({
                    "s": surface,
                    "st": traditional(surface),
                    "p": "" if punctuation else lemma["pinyin"],
                    "lemma": None if punctuation else lemma["id"],
                    "t": clock,
                    "e": clock + duration,
                })
                if not punctuation:
                    pinyin_words.append(lemma["pinyin"])
                clock += duration
            line = {
                "id": f"{spec['id']}_l{line_index + 1}",
                "idx": line_index,
                "startMs": start,
                "endMs": clock,
                "hanzi": hanzi,
                "hanziTrad": "".join(token["st"] for token in token_objects),
                "pinyin": " ".join(pinyin_words),
                "en": english,
                "tokens": token_objects,
                "refF0": None,
                "needsReview": False,
            }
            lines.append(line)
            clock += 260

        duration_ms = lines[-1]["endMs"] + 300 if lines else 0
        quiz = []
        content_tokens = [
            (line, index, token)
            for line in lines for index, token in enumerate(line["tokens"])
            if token["lemma"] is not None
        ]
        if content_tokens:
            line, token_index, token = content_tokens[0]
            answer = lemma_by_hanzi[token["s"]]
            line_ids = {t["lemma"] for t in line["tokens"] if t["lemma"] is not None}
            distractors = [
                lemma["id"] for lemma in lemma_by_hanzi.values()
                if lemma["pos"] == answer["pos"] and lemma["id"] not in line_ids
            ][:2]
            quiz.append({
                "type": "cloze", "lineId": line["id"],
                "tokenIndex": token_index, "distractors": distractors,
            })
        clips.append({
            "id": spec["id"],
            "version": 1,
            "title": spec["title"],
            "level": spec["level"],
            "topic": spec["topic"],
            "durationMs": duration_ms,
            "media": {"kind": "textCard", "url": None, "sha256": None, "bytes": 0},
            "creator": "Self-produced",
            "license": {"id": "own", "attribution": ""},
            "isSeed": True,
            "lines": lines,
            "quiz": quiz,
        })
    return clips


def resolve_lesson_ids(lesson, lemma_by_hanzi):
    """Turn the readable hanzi lists in the source into lemma IDs."""
    for step in lesson["steps"]:
        if "lemmaIds" in step:
            step["lemmaIds"] = [lemma_by_hanzi[word]["id"] for word in step["lemmaIds"]]
    return lesson


def validate(lemmas, clips, lessons, roleplays, tone_pairs):
    ids = [lemma["id"] for lemma in lemmas]
    assert len(ids) == len(set(ids)), "duplicate lemma IDs"
    assert len(lemmas) >= 250, f"only {len(lemmas)} lemmas"
    assert len(clips) >= 12, f"only {len(clips)} clips"
    assert len(roleplays) == 4
    assert len(tone_pairs) >= 20
    lemma_ids = set(ids)
    for lemma in lemmas:
        assert lemma["pinyin"], lemma["hanzi"]
        assert lemma["pinyinNum"], lemma["hanzi"]
        if lemma["pinyin"] == "None":
            raise ValueError(lemma)
    clip_ids = set()
    for clip in clips:
        assert clip["id"] not in clip_ids
        clip_ids.add(clip["id"])
        assert clip["license"]["id"]
        assert clip["lines"]
        assert not any(line.get("needsReview") for line in clip["lines"])
        for line in clip["lines"]:
            assert line["tokens"], line["hanzi"]
            previous_end = -1
            joined = ""
            for token in line["tokens"]:
                joined += token["s"]
                assert token["t"] <= token["e"]
                assert token["t"] >= previous_end, (line["id"], token)
                previous_end = token["e"]
                if token["lemma"] is not None:
                    assert token["lemma"] in lemma_ids, (line["id"], token)
            assert joined == line["hanzi"], (joined, line["hanzi"])
    assert len(lessons["lessons"]) == 3
    for lesson in lessons["lessons"]:
        assert lesson["steps"]
    for roleplay in roleplays:
        assert roleplay["start"] in roleplay["nodes"]
        for node in roleplay["nodes"].values():
            for expectation in node["expect"]:
                assert expectation["next"] in roleplay["nodes"] or expectation["next"] == "end"
    for pair in tone_pairs:
        assert 2 <= len(pair["items"]) <= 4
        assert pair["items"]


def write(name, payload):
    SEED.mkdir(parents=True, exist_ok=True)
    path = SEED / name
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {path.relative_to(ROOT)} ({path.stat().st_size:,} bytes)")


def main():
    lemmas = build_lemmas()
    lemma_by_hanzi = {lemma["hanzi"]: lemma for lemma in lemmas}
    max_word_length = max(len(lemma["hanzi"]) for lemma in lemmas)
    clips = build_clips(lemma_by_hanzi, max_word_length)
    lessons = dict(LESSONS)
    lessons = {
        "unit": lessons["unit"],
        "lessons": [resolve_lesson_ids(lesson, lemma_by_hanzi) for lesson in lessons["lessons"]],
    }
    validate(lemmas, clips, lessons, ROLEPLAYS, TONE_PAIRS)

    write("lemmas_seed.json", lemmas)
    write("clips_seed.json", clips)
    write("lessons_unit1.json", lessons)
    write("roleplays.json", ROLEPLAYS)
    write("tone_pairs.json", TONE_PAIRS)
    write("ai_defaults.json", AI_DEFAULTS)

    print(f"{len(lemmas)} lemmas, {len(clips)} clips, {len(TONE_PAIRS)} tone-pair sets")


if __name__ == "__main__":
    main()
