#!/usr/bin/env python3
"""Writes the two synthetic sample packs, images included. Needs Pillow.

All shapes are drawn here from scratch; nothing is traced or downloaded.
Afterwards run `dart run story_engine:seal` on each pack.
"""
import json
import pathlib
import sys

from PIL import Image, ImageDraw

S = 2  # supersampling


def canvas(w, h, color):
    image = Image.new("RGBA", (w * S, h * S), color)
    draw = ImageDraw.Draw(image)

    def box(x0, y0, x1, y1, fill, r=0):
        draw.rounded_rectangle([v * S for v in (x0, y0, x1, y1)], r * S, fill)

    def oval(x0, y0, x1, y1, fill):
        draw.ellipse([v * S for v in (x0, y0, x1, y1)], fill)

    def poly(points, fill):
        draw.polygon([(x * S, y * S) for x, y in points], fill)

    return image, box, oval, poly


def save(image, path):
    small = image.resize((image.width // S, image.height // S), Image.LANCZOS)
    small.save(path, "WEBP", quality=82, method=6)


def lobby(path):
    im, box, oval, poly = canvas(480, 600, "#d9c9a8")
    box(0, 370, 480, 600, "#8c6f56")
    for i in range(9):  # floor tiles
        poly([(i * 60, 370), (i * 60 + 4, 370), (i * 90 - 116, 600), (i * 90 - 124, 600)], "#765c47")
    box(40, 90, 230, 290, "#5b7a78", 6)  # letter boxes
    for r in range(4):
        for c in range(3):
            x, y = 52 + c * 58, 102 + r * 46
            box(x, y, x + 50, y + 38, "#7d9d99", 3)
            box(x + 10, y + 9, x + 40, y + 13, "#33504f")
    box(290, 60, 440, 370, "#6b4334", 4)  # door with a sun-shaped window
    box(304, 74, 426, 356, "#8a5a44", 4)
    oval(325, 100, 405, 180, "#f0d79a")
    for a, b in (((365, 100), (365, 180)), ((325, 140), (405, 140))):
        poly([a, (a[0] + 4, a[1]), (b[0] + 4, b[1] + 3), (b[0], b[1] + 3)], "#6b4334")
    oval(310, 260, 324, 274, "#e0b45a")
    box(110, 325, 230, 405, "#b98a55", 3)  # the parcel
    box(110, 359, 230, 369, "#e7d7b5")
    box(164, 325, 174, 405, "#e7d7b5")
    save(im, path)


def landing(path):
    im, box, oval, poly = canvas(480, 600, "#b9c7bf")
    for i in range(7):  # stairs
        box(0, 540 - i * 46, 300 - i * 34, 600 - i * 46, ["#7f6a5a", "#927b69"][i % 2])
    box(320, 40, 450, 210, "#eef3dc", 4)  # window over roofs
    poly([(320, 210), (320, 150), (365, 120), (400, 155), (450, 130), (450, 210)], "#a5664a")
    box(382, 40, 388, 210, "#5f5148")
    for x, h in ((330, 70), (375, 100), (420, 80)):  # potted plants
        box(x, 480, x + 34, 520, "#b0573b", 4)
        oval(x - 6, 480 - h, x + 40, 490, "#4d7350")
    save(im, path)


def table(path):
    im, box, oval, poly = canvas(480, 600, "#e6d5c3")
    for x in range(0, 480, 48):
        box(x, 0, x + 24, 330, "#dcc7b1")
    box(0, 330, 480, 600, "#7a3f3b")
    for x in range(-40, 480, 80):  # woven cloth
        poly([(x, 465), (x + 40, 425), (x + 80, 465), (x + 40, 505)], "#c98b4c")
        poly([(x + 18, 465), (x + 40, 443), (x + 62, 465), (x + 40, 487)], "#2f5d62")
    oval(140, 250, 300, 390, "#c0c7c5")  # pot
    box(195, 220, 245, 262, "#a4adab", 8)
    poly([(290, 300), (360, 270), (366, 284), (296, 336)], "#c0c7c5")
    for x in (330, 400):
        box(x, 350, x + 40, 400, "#b5452c", 8)
    save(im, path)


def person(path, skin, cloth, hair, scarf=False, glasses=False, beard=False, mouth=0):
    im, box, oval, poly = canvas(320, 400, (0, 0, 0, 0))
    box(50, 270, 270, 460, cloth, 60)
    if scarf:
        oval(76, 50, 244, 300, hair)
        poly([(110, 250), (210, 250), (180, 350), (140, 350)], hair)
    else:
        box(138, 220, 182, 290, skin, 10)
        oval(88, 48, 232, 200, hair)
    oval(100, 80, 220, 250, skin)
    if beard:
        poly([(104, 180), (216, 180), (196, 250), (160, 268), (124, 250)], hair)
        oval(134, 188, 186, 216, skin)
    for x in (132, 178):
        oval(x, 146, x + 12, 160, "#2a2220")
        poly([(x - 6, 134), (x + 18, 130 + mouth), (x + 18, 135 + mouth), (x - 6, 139)], "#2a2220")
        if glasses:
            box(x - 12, 138, x + 24, 142, "#2a2220")
            box(x - 12, 166, x + 24, 169, "#2a2220")
            box(x - 13, 138, x - 9, 169, "#2a2220")
            box(x + 21, 138, x + 25, 169, "#2a2220")
    box(144, 204, 176, 209, "#7d3b33", 2)
    save(im, path)


def when(kind, name, value, op="eq"):
    return {kind: name, "op": op, "value": value}


def to(*routes):
    return [{"when": r[1], "to": r[0]} if isinstance(r, tuple) else {"to": r} for r in routes]


def line(id, text, who=None, mood=None, cond=None, reveal=None):
    out = {"id": id}
    if who:
        out["speaker"] = who
    if mood:
        out["mood"] = mood
    out["text"] = text
    if cond:
        out["when"] = cond
    if reveal:
        out["reveal"] = reveal
    return out


def choice(id, text, next, cond=None, locked=None, effects=None):
    out = {"id": id, "text": text}
    if cond:
        out["when"] = cond
    if locked:
        out["locked"] = locked
    if effects:
        out["effects"] = effects
    out["next"] = next
    return out


MINA = when("truth", "owner", "mina")
KAVEH = when("truth", "owner", "kaveh")
TIME = when("var", "time_left", 1, "gte")
NO_TIME = "دیگر فرصتی نمانده است"


def ask(flag):
    return {"all": [TIME, when("var", flag, False)]}


def spend(flag, *more):
    return [{"add": "time_left", "by": -1}, {"set": flag, "value": True}, *more]


HUB_CHOICES = [
    choice("look_closer", "بسته را از نزدیک نگاه می‌کنم", to("closer"), ask("looked"),
           effects=spend("looked")),
    choice("ring_mina", "زنگ واحد مینا را می‌زنم", to("mina_door"), ask("rang_mina"),
           effects=spend("rang_mina", {"add": "bond_mina", "by": 1})),
    choice("ring_kaveh", "زنگ واحد کاوه را می‌زنم", to("kaveh_door"), ask("rang_kaveh"),
           effects=spend("rang_kaveh", {"add": "bond_kaveh", "by": 1})),
    choice("wait_more", "کمی کنار بسته صبر می‌کنم", to("hub"), TIME, NO_TIME,
           [{"add": "time_left", "by": -1}]),
    choice("make_up_mind", "تصمیمم را می‌گیرم", to("decide")),
]

PACKAGE = {
    "format": "dse.story", "contractVersion": 1, "packId": "sample_package", "start": "lobby",
    "variables": [
        {"id": "time_left", "type": "int", "min": 0, "max": 2, "initial": 2, "label": "فرصت"},
        {"id": "bond_mina", "type": "int", "min": 0, "max": 4, "initial": 2,
         "label": "آشنایی", "character": "mina"},
        {"id": "bond_kaveh", "type": "int", "min": 0, "max": 4, "initial": 2,
         "label": "آشنایی", "character": "kaveh"},
        {"id": "looked", "type": "bool", "initial": False},
        {"id": "rang_mina", "type": "bool", "initial": False},
        {"id": "rang_kaveh", "type": "bool", "initial": False},
        {"id": "note_seen", "type": "bool", "initial": False},
    ],
    "truths": [{"id": "owner", "type": "enum", "values": ["mina", "kaveh"],
                "draw": [{"value": "mina", "weight": 1}, {"value": "kaveh", "weight": 1}]}],
    "clues": [
        {"id": "paint_smell", "about": "owner", "note": "بسته بوی رنگ روغن می‌دهد."},
        {"id": "wood_dust", "about": "owner", "note": "روی بسته گرد چوب نشسته است."},
        {"id": "soft_inside", "about": "owner", "note": "داخل بسته چیز نرمی مثل قلم‌مو تکان می‌خورد."},
        {"id": "heavy_inside", "about": "owner", "note": "داخل بسته چیز سنگین و فلزی است."},
        {"id": "mina_waits", "about": "owner", "note": "مینا گفت منتظر وسایل نقاشی است."},
        {"id": "kaveh_waits", "about": "owner", "note": "کاوه گفت منتظر ابزار نجاری است."},
    ],
    "characters": [
        {"id": "mina", "name": "مینا", "portraits": {"calm": "mina_calm"}},
        {"id": "kaveh", "name": "کاوه", "portraits": {"calm": "kaveh_calm"}},
    ],
    "scenes": [
        {"id": "lobby", "background": "bg_lobby", "lines": [
            line("parcel", "کنار صندوق‌های پست، بسته‌ای بی‌نام مانده است."),
            line("smell", "نزدیکش بوی رنگ روغن می‌آید.", cond=MINA, reveal="paint_smell"),
            line("dust", "رویش گرد چوب نشسته است.", cond=KAVEH, reveal="wood_dust"),
            line("think", "باید تا شب بدانی مال کیست."),
        ], "choices": HUB_CHOICES[:3] + [HUB_CHOICES[4]]},
        {"id": "hub", "background": "bg_lobby", "lines": [
            line("back", "دوباره کنار بسته ایستاده‌ای."),
        ], "choices": HUB_CHOICES},
        {"id": "closer", "background": "bg_lobby", "lines": [
            line("lift", "بسته را آرام بلند می‌کنی."),
            line("soft", "سبک است و چیزی نرم در آن سُر می‌خورد.", cond=MINA, reveal="soft_inside"),
            line("heavy", "سنگین است و صدای فلز می‌دهد.", cond=KAVEH, reveal="heavy_inside"),
        ], "next": to("hub")},
        {"id": "mina_door", "background": "bg_landing", "lines": [
            line("open", "مینا در را باز می‌کند."),
            line("yes", "چند روز است منتظر قلم‌موهایم هستم.", "mina", "calm", MINA, "mina_waits"),
            line("no", "سفارشی نداشتم، ولی ممنون که پرسیدی.", "mina", "calm", KAVEH),
        ], "next": to("hub")},
        {"id": "kaveh_door", "background": "bg_landing", "lines": [
            line("open", "کاوه با دست‌های خاکی جلوی در می‌آید."),
            line("yes", "رندهٔ تازه‌ام قرار بود امروز برسد.", "kaveh", "calm", KAVEH, "kaveh_waits"),
            line("no", "نه، این هفته چیزی نخریده‌ام.", "kaveh", "calm", MINA),
        ], "next": to("hub")},
        {"id": "decide", "background": "bg_lobby", "lines": [
            line("evening", "چراغ راهرو روشن می‌شود. وقت تصمیم است."),
        ], "choices": [
            choice("hand_to_mina", "بسته را به مینا می‌دهم", to(("handed_over", MINA), "mix_up")),
            choice("hand_to_kaveh", "بسته را به کاوه می‌دهم", to(("handed_over", KAVEH), "mix_up")),
            choice("leave_note", "یادداشتی روی بسته می‌گذارم",
                   to(("note_read", when("var", "note_seen", True)), "note_lost"),
                   effects=[{"roll": "note_seen", "outcomes": [
                       {"value": True, "weight": 2}, {"value": False, "weight": 1}]}]),
        ]},
        {"id": "handed_over", "background": "bg_landing", "lines": [
            line("smile", "بسته با لبخند باز می‌شود."),
        ], "ending": "delivered"},
        {"id": "mix_up", "background": "bg_landing", "lines": [
            line("pause", "بسته باز می‌شود و سکوت کوتاهی می‌افتد."),
        ], "ending": "mixed_up"},
        {"id": "note_read", "background": "bg_lobby", "lines": [
            line("gone", "صبح، بسته رفته و زیر یادداشت نوشته‌اند: «ممنون همسایه»."),
        ], "ending": "note_answered"},
        {"id": "note_lost", "background": "bg_lobby", "lines": [
            line("still", "صبح، یادداشت افتاده و بسته هنوز همان‌جاست."),
        ], "ending": "note_unread"},
    ],
    "endings": [
        {"id": "delivered", "title": "به دست صاحبش رسید", "text": "بسته همان شب به خانهٔ خودش رفت."},
        {"id": "mixed_up", "title": "جابه‌جا شد", "text": "بسته به در اشتباهی رفت و فردا باید عذرخواهی کنی."},
        {"id": "note_answered", "title": "یادداشت جواب داد", "text": "صاحب بسته خودش پیدا شد."},
        {"id": "note_unread", "title": "یک شب دیگر", "text": "بسته یک شب دیگر در راهرو ماند."},
    ],
}

TEA = {
    "format": "dse.story", "contractVersion": 1, "packId": "sample_tea", "start": "table",
    "chapters": [{"id": "afternoon", "title": "عصر", "look": "late_sun"},
                 {"id": "evening", "title": "غروب", "look": "lamp"}],
    "looks": [
        {"id": "late_sun", "background": "#1f1410", "surface": "#2c1d17", "onSurface": "#f7ebdd",
         "muted": "#cdb7a4", "accent": "#f0a35a", "onAccent": "#241206", "outline": "#8a6a55",
         "vignette": 25},
        {"id": "lamp", "background": "#0b0d14", "surface": "#141824", "onSurface": "#eef0f6",
         "muted": "#a8afc2", "accent": "#e2b85c", "onAccent": "#1c1404", "outline": "#56607a",
         "vignette": 70},
    ],
    "topics": [{"id": "gift", "title": "بستهٔ روی طاقچه"}],
    "variables": [{"id": "mood", "type": "enum", "values": ["quiet", "warm"], "initial": "quiet",
                   "label": "حال مهمانی", "valueLabels": {"quiet": "آرام", "warm": "گرم"}}],
    "truths": [{"id": "gift_for", "type": "enum", "values": ["me", "neighbour"],
                "draw": [{"value": "me", "weight": 1}, {"value": "neighbour", "weight": 1}]}],
    "clues": [
        {"id": "ribbon", "about": "gift_for", "note": "روبان بسته همان رنگی است که دوست داری.",
         "topic": "gift", "time": {"order": 2, "label": "عصر، سر سفره"}},
        {"id": "name_tag", "about": "gift_for", "note": "روی بسته نام همسایه نوشته شده است.",
         "topic": "gift", "time": {"order": 2, "label": "عصر، سر سفره"}},
        {"id": "promise", "about": "gift_for", "note": "صبح بسته را از بازار خریده است.",
         "topic": "gift", "source": "aunt", "time": {"order": 1, "label": "صبح، بازار"}},
    ],
    "characters": [{"id": "aunt", "name": "خاله پری", "portraits": {"calm": "aunt_calm"}}],
    "scenes": [
        {"id": "table", "chapter": "afternoon", "background": "bg_table", "lines": [
            line("set", "سفره پهن است و خاله پری تازه نشسته."),
            line("ask", "راهِ گرمی بود. چه داری؟", "aunt", "calm"),
        ], "choices": [
            choice("pour_tea", "چای می‌ریزم", to("chat"), effects=[{"set": "mood", "value": "warm"}]),
            choice("bring_sherbet", "شربت می‌آورم", to("chat")),
        ]},
        {"id": "chat", "chapter": "afternoon", "background": "bg_table", "lines": [
            line("sip", "خاله پری جرعه‌ای می‌نوشد."),
            line("see_ribbon", "چشمت به بستهٔ روی طاقچه می‌افتد. روبانش سبز است.",
                 cond=when("truth", "gift_for", "me"), reveal="ribbon"),
            line("see_tag", "چشمت به بستهٔ روی طاقچه می‌افتد. نامی روی آن است.",
                 cond=when("truth", "gift_for", "neighbour"), reveal="name_tag"),
            line("story", "بنشین تا یک خاطره بگویم.", "aunt", "calm", when("var", "mood", "warm")),
        ], "next": to(("long_visit", when("var", "mood", "warm")), "short_visit")},
        {"id": "long_visit", "chapter": "evening", "background": "bg_table", "lines": [
            line("dusk", "چراغ را روشن می‌کنی."),
            line("late", "تا غروب حرف می‌زنید."),
            line("market", "آن بسته را صبح از بازار خریدم.", "aunt", "calm", reveal="promise"),
        ], "ending": "stayed"},
        {"id": "short_visit", "chapter": "evening", "background": "bg_table",
         "lines": [line("soon", "خنک که شد، بلند می‌شود.")], "ending": "left_early"},
    ],
    "endings": [
        {"id": "stayed", "title": "مهمانی بلند", "text": "خاله پری تا شب ماند."},
        {"id": "left_early", "title": "دیدار کوتاه", "text": "خاله پری زود رفت و قول داد برگردد."},
    ],
}


def media(id, alt):
    kind = "background" if id.startswith("bg_") else "portrait"
    return {"id": id, "kind": kind, "path": f"media/{id}.webp", "alt": alt}


def write(root, story, version, title, items):
    folder = root / story["packId"]
    (folder / "media").mkdir(parents=True, exist_ok=True)
    manifest = {
        "format": "dse.manifest", "contractVersion": 1, "packId": story["packId"],
        "packVersion": version, "title": title, "locale": "fa", "classification": "synthetic",
        "story": {}, "media": [media(id, alt) for id, alt, _ in items],
    }
    for id, _, draw in items:
        draw(folder / "media" / f"{id}.webp")
    for name, data in (("story", story), ("manifest", manifest)):
        (folder / f"{name}.json").write_text(
            json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main():
    root = pathlib.Path(sys.argv[1])
    write(root, PACKAGE, "0.1.0", "بستهٔ بی‌نام", [
        ("bg_lobby", "راهروی ورودی ساختمان با صندوق‌های پست و یک بسته روی زمین", lobby),
        ("bg_landing", "پاگرد پله‌ها با پنجره و چند گلدان", landing),
        ("mina_calm", "مینا، زنی با روسری آبی و عینک",
         lambda p: person(p, "#e3b592", "#7b4b6a", "#3f6f8f", scarf=True, glasses=True)),
        ("kaveh_calm", "کاوه، مردی با ریش کوتاه و پیراهن سبز",
         lambda p: person(p, "#c98f69", "#5d7a4c", "#3a2a22", beard=True, mouth=3)),
    ])
    write(root, TEA, "0.2.0", "یک استکان", [
        ("bg_table", "سفره با قوری و دو استکان چای", table),
        ("aunt_calm", "خاله پری با روسری نارنجی",
         lambda p: person(p, "#dcae8c", "#39545c", "#c2743a", scarf=True, mouth=2)),
    ])


if __name__ == "__main__":
    main()
