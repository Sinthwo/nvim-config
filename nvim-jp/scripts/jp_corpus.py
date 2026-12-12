#!/usr/bin/env python3
"""Offline JMdict + KANJIDIC2 SQLite indexer and query backend.

Uses only the Python 3 standard library. Imports explicitly user-supplied
official EDRDG JMdict and KANJIDIC2 XML (or .gz) files into a local SQLite
database with normalized spelling/reading/meaning indexes, classical Kangxi
radical lookup, and accurate source-attributed Kanji metadata (without JLPT
inference). Never performs network requests or downloads datasets.

Attribution / Licences (for user-supplied EDRDG data):
  - JMdict and KANJIDIC2 are the property of the Electronic Dictionary Research
    and Development Group (EDRDG) and used under CC BY-SA 4.0.
  - Non-English JMdict glosses (including German) are subject to the copyrights
    of their respective compilers per the EDRDG licence statement.
"""

from __future__ import annotations

import argparse
import gzip
import json
import os
import re
import sqlite3
import sys
import tempfile
import time
import unicodedata
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, BinaryIO, Dict, Iterable, List, Optional, Sequence, Tuple

SCHEMA_VERSION = 1
XML_LANG_ATTR = "{http://www.w3.org/XML/1998/namespace}lang"
BATCH_SIZE = 2000

JMDICT_LICENCE = (
    "EDRDG JMdict (CC BY-SA 4.0); non-English glosses (e.g. German) are "
    "governed by their respective compilers' copyrights per EDRDG licence"
)
KANJIDIC_LICENCE = "EDRDG KANJIDIC2 (CC BY-SA 4.0); see the EDRDG licence statement"

# Classical 214 Kangxi radicals: U+2F00..U+2FD5 in exact Kangxi order 1..214.
# NFKC normalizes each Kangxi radical codepoint to its canonical CJK character.
KANGXI_NUM_TO_GLYPH: Dict[int, str] = {
    n: unicodedata.normalize("NFKC", chr(0x2F00 + n - 1)) for n in range(1, 215)
}
KANGXI_GLYPH_TO_NUM: Dict[str, int] = {}
for _n, _glyph in KANGXI_NUM_TO_GLYPH.items():
    KANGXI_GLYPH_TO_NUM[chr(0x2F00 + _n - 1)] = _n
    KANGXI_GLYPH_TO_NUM[_glyph] = _n

RADICAL_QUERY_RE = re.compile(
    r"^(?:#|radical\s*|rad\s*|部首\s*)?(\d{1,3})$", re.IGNORECASE
)
JMDICT_DATE_RE = re.compile(rb"JMdict created:\s*(\d{4}-\d{2}-\d{2})")
FTS_TOKEN_RE = re.compile(r"[\w]+", re.UNICODE)

# Small Hepburn/Kunrei romaji -> hiragana table mirroring lua/jp/romaji.lua.
ROMAJI_TO_HIRA: Dict[str, str] = {
    "a": "あ", "i": "い", "u": "う", "e": "え", "o": "お",
    "ka": "か", "ki": "き", "ku": "く", "ke": "け", "ko": "こ",
    "sa": "さ", "shi": "し", "si": "し", "su": "す", "se": "せ", "so": "そ",
    "ta": "た", "chi": "ち", "ti": "ち", "tsu": "つ", "tu": "つ", "te": "て", "to": "と",
    "na": "な", "ni": "に", "nu": "ぬ", "ne": "ね", "no": "の",
    "ha": "は", "hi": "ひ", "fu": "ふ", "hu": "ふ", "he": "へ", "ho": "ほ",
    "ma": "ま", "mi": "み", "mu": "む", "me": "め", "mo": "も",
    "ya": "や", "yu": "ゆ", "yo": "よ",
    "ra": "ら", "ri": "り", "ru": "る", "re": "れ", "ro": "ろ",
    "wa": "わ", "wo": "を", "wi": "ゐ", "we": "ゑ",
    "ga": "が", "gi": "ぎ", "gu": "ぐ", "ge": "げ", "go": "ご",
    "za": "ざ", "ji": "じ", "zi": "じ", "zu": "ず", "ze": "ぜ", "zo": "ぞ",
    "da": "だ", "di": "ぢ", "du": "づ", "de": "で", "do": "ど",
    "ba": "ば", "bi": "び", "bu": "ぶ", "be": "べ", "bo": "ぼ",
    "pa": "ぱ", "pi": "ぴ", "pu": "ぷ", "pe": "ぺ", "po": "ぽ",
    "vu": "ゔ",
    "kya": "きゃ", "kyu": "きゅ", "kyo": "きょ",
    "gya": "ぎゃ", "gyu": "ぎゅ", "gyo": "ぎょ",
    "sha": "しゃ", "shu": "しゅ", "sho": "しょ",
    "sya": "しゃ", "syu": "しゅ", "syo": "しょ",
    "ja": "じゃ", "ju": "じゅ", "jo": "じょ",
    "zya": "じゃ", "zyu": "じゅ", "zyo": "じょ",
    "jya": "じゃ", "jyu": "じゅ", "jyo": "じょ",
    "cha": "ちゃ", "chu": "ちゅ", "cho": "ちょ",
    "tya": "ちゃ", "tyu": "ちゅ", "tyo": "ちょ",
    "cya": "ちゃ", "cyu": "ちゅ", "cyo": "ちょ",
    "dya": "ぢゃ", "dyu": "ぢゅ", "dyo": "ぢょ",
    "nya": "にゃ", "nyu": "にゅ", "nyo": "にょ",
    "hya": "ひゃ", "hyu": "ひゅ", "hyo": "ひょ",
    "bya": "びゃ", "byu": "びゅ", "byo": "びょ",
    "pya": "ぴゃ", "pyu": "ぴゅ", "pyo": "ぴょ",
    "mya": "みゃ", "myu": "みゅ", "myo": "みょ",
    "rya": "りゃ", "ryu": "りゅ", "ryo": "りょ",
    "xa": "ぁ", "xi": "ぃ", "xu": "ぅ", "xe": "ぇ", "xo": "ぉ",
    "xya": "ゃ", "xyu": "ゅ", "xyo": "ょ", "xtu": "っ", "xtsu": "っ", "xwa": "ゎ",
    "la": "ぁ", "li": "ぃ", "lu": "ぅ", "le": "ぇ", "lo": "ぉ",
    "lya": "ゃ", "lyu": "ゅ", "lyo": "ょ", "ltu": "っ", "ltsu": "っ", "lwa": "ゎ",
    "she": "しぇ", "je": "じぇ", "che": "ちぇ",
    "fa": "ふぁ", "fi": "ふぃ", "fe": "ふぇ", "fo": "ふぉ",
    "va": "ゔぁ", "vi": "ゔぃ", "ve": "ゔぇ", "vo": "ゔぉ",
    "thi": "てぃ", "dhi": "でぃ", "twu": "とぅ", "dwu": "どぅ",
}
MACRONS: Dict[str, str] = {
    "ā": "a", "ī": "i", "ū": "u", "ē": "e", "ō": "o",
    "Ā": "a", "Ī": "i", "Ū": "u", "Ē": "e", "Ō": "o",
}
CONSONANTS = set("bcdfghjklmpqrstvwxyz")
VOWELS_Y = set("aeiouy")


class CorpusError(Exception):
    """Domain error surfaced cleanly as CLI/JSON error output."""


def configure_stdio() -> None:
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            try:
                reconfigure(encoding="utf-8", errors="replace")
            except Exception:
                pass


def katakana_to_hiragana(text: str) -> str:
    out: List[str] = []
    for ch in text:
        code = ord(ch)
        if 0x30A1 <= code <= 0x30F6:
            out.append(chr(code - 0x60))
        else:
            out.append(ch)
    return "".join(out)


def normalize_ja(text: str) -> str:
    s = unicodedata.normalize("NFKC", text.strip()).lower()
    s = katakana_to_hiragana(s)
    return " ".join(s.split())


def normalize_text(text: str) -> str:
    s = unicodedata.normalize("NFKC", text.strip()).casefold()
    return " ".join(s.split())


def normalize_kanji_reading(reading: str) -> Tuple[str, str]:
    norm = normalize_ja(reading)
    stem_part = norm.split(".", 1)[0]
    full_clean = norm.replace(".", "").replace("-", "")
    stem_clean = stem_part.replace("-", "")
    return full_clean, stem_clean


def romaji_to_hiragana(text: str) -> Optional[str]:
    """Convert pure romaji (with optional macrons/apostrophe) to hiragana.

    Returns None if text contains non-romaji characters or cannot be cleanly
    transcribed into hiragana (so English/German words like 'school' return None).
    """
    raw = text.strip()
    if not raw:
        return None
    low = raw.lower()
    if low == "konnichiwa":
        return "こんにちは"
    chars = list(raw)
    n = len(chars)
    for ch in chars:
        if not (ch.isascii() and ch.isalpha()) and ch not in MACRONS and ch != "'":
            return None

    out: List[str] = []
    i = 0
    while i < n:
        ch = chars[i]
        cur = MACRONS.get(ch, ch.lower())
        nxt = MACRONS.get(chars[i + 1], chars[i + 1].lower()) if i + 1 < n else ""
        aft = MACRONS.get(chars[i + 2], chars[i + 2].lower()) if i + 2 < n else ""

        if cur == "n" and nxt == "'":
            out.append("ん")
            i += 2
            continue
        if cur == "n" and nxt not in VOWELS_Y:
            out.append("ん")
            if nxt == "n" and aft not in VOWELS_Y:
                i += 2
            else:
                i += 1
            continue
        if cur in CONSONANTS and (
            cur == nxt or (cur == "t" and nxt == "c" and aft == "h")
        ):
            out.append("っ")
            i += 1
            continue

        key = ""
        found: Optional[str] = None
        length = 0
        long_vowel: Optional[str] = None
        for j in range(i, min(n, i + 4)):
            c = chars[j]
            mv = MACRONS.get(c)
            key += mv if mv is not None else c.lower()
            if key in ROMAJI_TO_HIRA:
                found = ROMAJI_TO_HIRA[key]
                length = j - i + 1
                long_vowel = mv
            if mv is not None:
                break
        if not found:
            return None
        out.append(found)
        if long_vowel is not None:
            out.append(ROMAJI_TO_HIRA["u" if long_vowel == "o" else long_vowel])
        i += length
    return "".join(out)


def next_prefix(prefix: str) -> Optional[str]:
    if not prefix:
        return None
    last = ord(prefix[-1])
    if last >= 0x10FFFF:
        return None
    return prefix[:-1] + chr(last + 1)


def is_cjk_ideograph(ch: str) -> bool:
    code = ord(ch)
    return (
        (0x4E00 <= code <= 0x9FFF)
        or (0x3400 <= code <= 0x4DBF)
        or (0xF900 <= code <= 0xFAFF)
        or (0x20000 <= code <= 0x2FA1F)
    )


def grade_label(grade: Optional[int]) -> Optional[str]:
    if grade is None:
        return None
    if 1 <= grade <= 6:
        return f"Kyōiku grade {grade} (KANJIDIC2)"
    if grade == 8:
        return "Jōyō secondary school (KANJIDIC2)"
    if grade == 9:
        return "Jinmeiyō (KANJIDIC2)"
    if grade == 10:
        return "Jinmeiyō variant of Jōyō (KANJIDIC2)"
    return f"Grade {grade} (KANJIDIC2)"


def parse_radical_query(query: str) -> Optional[int]:
    q = query.strip()
    if not q:
        return None
    if len(q) == 1 and q in KANGXI_GLYPH_TO_NUM:
        return KANGXI_GLYPH_TO_NUM[q]
    m = RADICAL_QUERY_RE.match(q)
    if m:
        num = int(m.group(1))
        if 1 <= num <= 214:
            return num
    return None


def compute_jmdict_priority(pri_tags: Iterable[str]) -> int:
    best = 1000
    for tag in pri_tags:
        if tag in ("ichi1", "news1", "spec1", "gai1"):
            best = min(best, 10)
        elif tag.startswith("nf") and len(tag) == 4 and tag[2:].isdigit():
            best = min(best, 20 + int(tag[2:]))
        elif tag in ("ichi2", "news2", "spec2", "gai2"):
            best = min(best, 100)
    return best


def strip_ns(tag: str) -> str:
    if "}" in tag:
        return tag.rsplit("}", 1)[1]
    return tag


def open_xml_stream(path: Path) -> Tuple[BinaryIO, bytes]:
    if not path.exists():
        raise CorpusError(f"Input file does not exist: {path}")
    if not path.is_file():
        raise CorpusError(f"Input path is not a regular file: {path}")
    try:
        with open(path, "rb") as probe:
            magic = probe.read(2)
        is_gz = magic == b"\x1f\x8b"
        stream: BinaryIO = gzip.open(path, "rb") if is_gz else open(path, "rb")
        try:
            head = stream.read(4096)
            stream.seek(0)
        except Exception:
            stream.close()
            raise
    except (gzip.BadGzipFile, EOFError, OSError) as exc:
        raise CorpusError(f"Could not read XML file {path}: {exc}") from exc
    return stream, head


def has_fts5(conn: sqlite3.Connection) -> bool:
    try:
        conn.execute("CREATE VIRTUAL TABLE _fts5_probe USING fts5(x)")
        conn.execute("DROP TABLE _fts5_probe")
        return True
    except sqlite3.OperationalError:
        return False


def create_schema(conn: sqlite3.Connection, use_fts5: bool) -> None:
    statements = [
        """
        CREATE TABLE meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        )
        """,
        """
        CREATE TABLE words (
            ent_seq INTEGER PRIMARY KEY,
            word TEXT NOT NULL,
            reading TEXT NOT NULL,
            word_type TEXT NOT NULL,
            meaning_en TEXT NOT NULL,
            meaning_de TEXT NOT NULL,
            meaning TEXT NOT NULL,
            source TEXT NOT NULL,
            priority INTEGER NOT NULL DEFAULT 1000
        )
        """,
        """
        CREATE TABLE word_forms (
            id INTEGER PRIMARY KEY,
            ent_seq INTEGER NOT NULL,
            form TEXT NOT NULL,
            form_norm TEXT NOT NULL,
            kind TEXT NOT NULL,
            pos INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY (ent_seq) REFERENCES words(ent_seq)
        )
        """,
        """
        CREATE TABLE word_glosses (
            id INTEGER PRIMARY KEY,
            ent_seq INTEGER NOT NULL,
            lang TEXT NOT NULL,
            gloss TEXT NOT NULL,
            gloss_norm TEXT NOT NULL,
            FOREIGN KEY (ent_seq) REFERENCES words(ent_seq)
        )
        """,
        """
        CREATE TABLE kanji (
            literal TEXT PRIMARY KEY,
            strokes INTEGER,
            radical_classical INTEGER,
            radical_nelson INTEGER,
            grade INTEGER,
            frequency INTEGER,
            on_json TEXT NOT NULL,
            kun_json TEXT NOT NULL,
            meaning_en_json TEXT NOT NULL,
            meaning_de_json TEXT NOT NULL,
            reading TEXT NOT NULL,
            meaning_en TEXT NOT NULL,
            meaning_de TEXT NOT NULL,
            meaning TEXT NOT NULL,
            source TEXT NOT NULL
        )
        """,
        """
        CREATE TABLE kanji_readings (
            id INTEGER PRIMARY KEY,
            literal TEXT NOT NULL,
            kind TEXT NOT NULL,
            reading TEXT NOT NULL,
            reading_norm TEXT NOT NULL,
            reading_stem_norm TEXT NOT NULL,
            FOREIGN KEY (literal) REFERENCES kanji(literal)
        )
        """,
        """
        CREATE TABLE kanji_meanings (
            id INTEGER PRIMARY KEY,
            literal TEXT NOT NULL,
            lang TEXT NOT NULL,
            meaning TEXT NOT NULL,
            meaning_norm TEXT NOT NULL,
            FOREIGN KEY (literal) REFERENCES kanji(literal)
        )
        """,
    ]
    if use_fts5:
        statements.extend(
            [
                """
                CREATE VIRTUAL TABLE word_glosses_fts USING fts5(
                    gloss_norm,
                    lang UNINDEXED,
                    ent_seq UNINDEXED,
                    tokenize = 'unicode61 remove_diacritics 2'
                )
                """,
                """
                CREATE VIRTUAL TABLE kanji_meanings_fts USING fts5(
                    meaning_norm,
                    lang UNINDEXED,
                    literal UNINDEXED,
                    tokenize = 'unicode61 remove_diacritics 2'
                )
                """,
            ]
        )
    for stmt in statements:
        conn.execute(stmt)


def create_indexes(conn: sqlite3.Connection) -> None:
    statements = [
        "CREATE INDEX idx_word_forms_norm ON word_forms(form_norm, kind, pos)",
        "CREATE INDEX idx_word_forms_ent ON word_forms(ent_seq)",
        "CREATE INDEX idx_word_glosses_norm ON word_glosses(gloss_norm, lang)",
        "CREATE INDEX idx_word_glosses_ent ON word_glosses(ent_seq)",
        "CREATE INDEX idx_kanji_radical ON kanji(radical_classical, strokes, frequency, grade)",
        "CREATE INDEX idx_kanji_grade ON kanji(grade)",
        "CREATE INDEX idx_kanji_freq ON kanji(frequency)",
        "CREATE INDEX idx_kanji_readings_norm ON kanji_readings(reading_norm)",
        "CREATE INDEX idx_kanji_readings_stem ON kanji_readings(reading_stem_norm)",
        "CREATE INDEX idx_kanji_readings_lit ON kanji_readings(literal)",
        "CREATE INDEX idx_kanji_meanings_norm ON kanji_meanings(meaning_norm, lang)",
        "CREATE INDEX idx_kanji_meanings_lit ON kanji_meanings(literal)",
    ]
    for stmt in statements:
        conn.execute(stmt)


def format_bilingual_meaning(
    meaning_en: str, meaning_de: str, base_source: str
) -> Tuple[str, str]:
    if meaning_de and meaning_en:
        return f"DE: {meaning_de} | EN: {meaning_en}", f"{base_source}; EN+DE"
    if meaning_en:
        return meaning_en, base_source
    if meaning_de:
        return meaning_de, f"{base_source}; DE"
    return "", base_source


def dedupe_preserve(items: Iterable[str]) -> List[str]:
    seen = set()
    out: List[str] = []
    for item in items:
        if item and item not in seen:
            seen.add(item)
            out.append(item)
    return out


def import_jmdict(
    conn: sqlite3.Connection, jmdict_path: Path, use_fts5: bool
) -> Dict[str, Any]:
    stream, head = open_xml_stream(jmdict_path)
    date_match = JMDICT_DATE_RE.search(head)
    jmdict_date = date_match.group(1).decode("ascii") if date_match else ""

    word_rows: List[Tuple[Any, ...]] = []
    form_rows: List[Tuple[Any, ...]] = []
    gloss_rows: List[Tuple[Any, ...]] = []
    fts_rows: List[Tuple[Any, ...]] = []

    word_count = 0
    german_count = 0

    def flush() -> None:
        if word_rows:
            conn.executemany(
                """
                INSERT OR REPLACE INTO words
                    (ent_seq, word, reading, word_type, meaning_en, meaning_de,
                     meaning, source, priority)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                word_rows,
            )
            word_rows.clear()
        if form_rows:
            conn.executemany(
                """
                INSERT INTO word_forms (ent_seq, form, form_norm, kind, pos)
                VALUES (?, ?, ?, ?, ?)
                """,
                form_rows,
            )
            form_rows.clear()
        if gloss_rows:
            conn.executemany(
                """
                INSERT INTO word_glosses (ent_seq, lang, gloss, gloss_norm)
                VALUES (?, ?, ?, ?)
                """,
                gloss_rows,
            )
            gloss_rows.clear()
        if use_fts5 and fts_rows:
            conn.executemany(
                """
                INSERT INTO word_glosses_fts (gloss_norm, lang, ent_seq)
                VALUES (?, ?, ?)
                """,
                fts_rows,
            )
            fts_rows.clear()

    try:
        root: Optional[ET.Element] = None
        for event, elem in ET.iterparse(stream, events=("start", "end")):
            tag = strip_ns(elem.tag)
            if event == "start":
                if root is None:
                    root = elem
                    if tag != "JMdict":
                        raise CorpusError(
                            f"Expected <JMdict> root element in {jmdict_path}, found <{tag}>."
                        )
                continue

            if tag != "entry":
                continue

            ent_seq_text = (elem.findtext("ent_seq") or "").strip()
            if not ent_seq_text or not ent_seq_text.isdigit():
                root.clear()
                continue
            ent_seq = int(ent_seq_text)

            k_forms: List[str] = []
            r_entries: List[Tuple[str, bool, List[str]]] = []
            pri_tags: List[str] = []

            for k_ele in elem.findall("k_ele"):
                keb = (k_ele.findtext("keb") or "").strip()
                if keb:
                    k_forms.append(keb)
                for pri in k_ele.findall("ke_pri"):
                    if pri.text:
                        pri_tags.append(pri.text.strip())

            for r_ele in elem.findall("r_ele"):
                reb = (r_ele.findtext("reb") or "").strip()
                if reb:
                    nokanji = r_ele.find("re_nokanji") is not None
                    restr = [
                        (r.text or "").strip()
                        for r in r_ele.findall("re_restr")
                        if r.text and r.text.strip()
                    ]
                    r_entries.append((reb, nokanji, restr))
                for pri in r_ele.findall("re_pri"):
                    if pri.text:
                        pri_tags.append(pri.text.strip())

            if not r_entries and not k_forms:
                root.clear()
                continue

            if k_forms:
                primary_word = k_forms[0]
                chosen_reading = ""
                for reb, nokanji, restr in r_entries:
                    if not nokanji and (not restr or primary_word in restr):
                        chosen_reading = reb
                        break
                if not chosen_reading and r_entries:
                    chosen_reading = r_entries[0][0]
            else:
                primary_word = r_entries[0][0]
                chosen_reading = r_entries[0][0]

            pos_all: List[str] = []
            current_pos: List[str] = []
            gloss_en: List[str] = []
            gloss_de: List[str] = []

            for sense in elem.findall("sense"):
                sense_pos = [
                    (p.text or "").strip()
                    for p in sense.findall("pos")
                    if p.text and p.text.strip()
                ]
                if sense_pos:
                    current_pos = sense_pos
                pos_all.extend(current_pos)

                for gloss in sense.findall("gloss"):
                    lang = (
                        gloss.attrib.get(XML_LANG_ATTR)
                        or gloss.attrib.get("xml:lang")
                        or "eng"
                    ).strip().lower()
                    text = "".join(gloss.itertext()).strip()
                    if not text:
                        continue
                    if lang in ("eng", "en"):
                        gloss_en.append(text)
                    elif lang in ("ger", "deu", "de"):
                        gloss_de.append(text)

            gloss_en = dedupe_preserve(gloss_en)
            gloss_de = dedupe_preserve(gloss_de)
            pos_unique = dedupe_preserve(pos_all)

            meaning_en = "; ".join(gloss_en)
            meaning_de = "; ".join(gloss_de)
            meaning, source = format_bilingual_meaning(
                meaning_en, meaning_de, "JMdict (EDRDG)"
            )
            if not meaning:
                root.clear()
                continue

            if meaning_de:
                german_count += 1
            word_type = "; ".join(pos_unique[:3])
            priority = compute_jmdict_priority(pri_tags)

            word_rows.append(
                (
                    ent_seq,
                    primary_word,
                    chosen_reading,
                    word_type,
                    meaning_en,
                    meaning_de,
                    meaning,
                    source,
                    priority,
                )
            )

            seen_forms = set()
            for idx, keb in enumerate(k_forms):
                norm = normalize_ja(keb)
                if norm and ("k", norm) not in seen_forms:
                    seen_forms.add(("k", norm))
                    form_rows.append((ent_seq, keb, norm, "k", idx))
            for idx, (reb, _, _) in enumerate(r_entries):
                norm = normalize_ja(reb)
                if norm and ("r", norm) not in seen_forms:
                    seen_forms.add(("r", norm))
                    form_rows.append((ent_seq, reb, norm, "r", idx))

            seen_glosses = set()
            for lang_code, glosses in (("en", gloss_en), ("de", gloss_de)):
                for g in glosses:
                    gn = normalize_text(g)
                    if gn and (lang_code, gn) not in seen_glosses:
                        seen_glosses.add((lang_code, gn))
                        gloss_rows.append((ent_seq, lang_code, g, gn))
                        if use_fts5:
                            fts_rows.append((gn, lang_code, ent_seq))

            word_count += 1
            if len(word_rows) >= BATCH_SIZE:
                flush()
            root.clear()

        flush()
        if root is None or word_count == 0:
            raise CorpusError(f"No JMdict entries found in {jmdict_path}.")
    except (ET.ParseError, gzip.BadGzipFile, EOFError, OSError) as exc:
        raise CorpusError(f"Invalid JMdict XML in {jmdict_path}: {exc}") from exc
    finally:
        stream.close()

    return {
        "word_count": word_count,
        "word_german_count": german_count,
        "jmdict_date": jmdict_date,
    }


def parse_optional_int(text: Optional[str]) -> Optional[int]:
    if not text:
        return None
    s = text.strip()
    if s.isdigit():
        return int(s)
    return None


def import_kanjidic2(
    conn: sqlite3.Connection, kanjidic_path: Path, use_fts5: bool
) -> Dict[str, Any]:
    stream, _ = open_xml_stream(kanjidic_path)

    kanji_rows: List[Tuple[Any, ...]] = []
    reading_rows: List[Tuple[Any, ...]] = []
    meaning_rows: List[Tuple[Any, ...]] = []
    fts_rows: List[Tuple[Any, ...]] = []

    kanji_count = 0
    header_info: Dict[str, str] = {
        "file_version": "",
        "database_version": "",
        "date_of_creation": "",
    }

    def flush() -> None:
        if kanji_rows:
            conn.executemany(
                """
                INSERT OR REPLACE INTO kanji
                    (literal, strokes, radical_classical, radical_nelson,
                     grade, frequency, on_json, kun_json,
                     meaning_en_json, meaning_de_json,
                     reading, meaning_en, meaning_de, meaning, source)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                kanji_rows,
            )
            kanji_rows.clear()
        if reading_rows:
            conn.executemany(
                """
                INSERT INTO kanji_readings
                    (literal, kind, reading, reading_norm, reading_stem_norm)
                VALUES (?, ?, ?, ?, ?)
                """,
                reading_rows,
            )
            reading_rows.clear()
        if meaning_rows:
            conn.executemany(
                """
                INSERT INTO kanji_meanings (literal, lang, meaning, meaning_norm)
                VALUES (?, ?, ?, ?)
                """,
                meaning_rows,
            )
            meaning_rows.clear()
        if use_fts5 and fts_rows:
            conn.executemany(
                """
                INSERT INTO kanji_meanings_fts (meaning_norm, lang, literal)
                VALUES (?, ?, ?)
                """,
                fts_rows,
            )
            fts_rows.clear()

    try:
        root: Optional[ET.Element] = None
        for event, elem in ET.iterparse(stream, events=("start", "end")):
            tag = strip_ns(elem.tag)
            if event == "start":
                if root is None:
                    root = elem
                    if tag != "kanjidic2":
                        raise CorpusError(
                            f"Expected <kanjidic2> root element in {kanjidic_path}, found <{tag}>."
                        )
                continue

            if tag == "header":
                header_info["file_version"] = (
                    elem.findtext("file_version") or ""
                ).strip()
                header_info["database_version"] = (
                    elem.findtext("database_version") or ""
                ).strip()
                header_info["date_of_creation"] = (
                    elem.findtext("date_of_creation") or ""
                ).strip()
                root.clear()
                continue

            if tag != "character":
                continue

            literal = (elem.findtext("literal") or "").strip()
            if not literal:
                root.clear()
                continue

            radical_classical: Optional[int] = None
            radical_nelson: Optional[int] = None
            rad_elem = elem.find("radical")
            if rad_elem is not None:
                for rv in rad_elem.findall("rad_value"):
                    rtype = (rv.attrib.get("rad_type") or "").strip()
                    val = parse_optional_int(rv.text)
                    if rtype == "classical" and val is not None and 1 <= val <= 214:
                        radical_classical = val
                    elif rtype == "nelson_c" and val is not None and 1 <= val <= 214:
                        radical_nelson = val

            strokes: Optional[int] = None
            grade: Optional[int] = None
            frequency: Optional[int] = None
            misc = elem.find("misc")
            if misc is not None:
                # Per KANJIDIC2 DTD, the first <stroke_count> is the accepted count.
                sc = misc.find("stroke_count")
                if sc is not None:
                    strokes = parse_optional_int(sc.text)
                grade = parse_optional_int(misc.findtext("grade"))
                frequency = parse_optional_int(misc.findtext("freq"))
                # Intentionally ignore deprecated pre-2010 <jlpt>; never infer JLPT.

            on_list: List[str] = []
            kun_list: List[str] = []
            meaning_en_list: List[str] = []
            meaning_de_list: List[str] = []

            rm = elem.find("reading_meaning")
            if rm is not None:
                for rmgroup in rm.findall("rmgroup"):
                    for r in rmgroup.findall("reading"):
                        rtype = (r.attrib.get("r_type") or "").strip()
                        rtext = (r.text or "").strip()
                        if not rtext:
                            continue
                        if rtype == "ja_on":
                            on_list.append(rtext)
                        elif rtype == "ja_kun":
                            kun_list.append(rtext)
                    for m in rmgroup.findall("meaning"):
                        mlang = (m.attrib.get("m_lang") or "en").strip().lower()
                        mtext = "".join(m.itertext()).strip()
                        if not mtext:
                            continue
                        if mlang in ("en", "eng", ""):
                            meaning_en_list.append(mtext)
                        elif mlang in ("de", "ger", "deu"):
                            meaning_de_list.append(mtext)

            on_list = dedupe_preserve(on_list)
            kun_list = dedupe_preserve(kun_list)
            meaning_en_list = dedupe_preserve(meaning_en_list)
            meaning_de_list = dedupe_preserve(meaning_de_list)

            reading_parts: List[str] = []
            if on_list:
                reading_parts.append(", ".join(on_list))
            if kun_list:
                reading_parts.append(", ".join(kun_list))
            reading_summary = " / ".join(reading_parts)

            meaning_en = "; ".join(meaning_en_list)
            meaning_de = "; ".join(meaning_de_list)
            meaning_summary, source = format_bilingual_meaning(
                meaning_en, meaning_de, "KANJIDIC2 (EDRDG)"
            )

            kanji_rows.append(
                (
                    literal,
                    strokes,
                    radical_classical,
                    radical_nelson,
                    grade,
                    frequency,
                    json.dumps(on_list, ensure_ascii=False),
                    json.dumps(kun_list, ensure_ascii=False),
                    json.dumps(meaning_en_list, ensure_ascii=False),
                    json.dumps(meaning_de_list, ensure_ascii=False),
                    reading_summary,
                    meaning_en,
                    meaning_de,
                    meaning_summary,
                    source,
                )
            )

            seen_readings = set()
            for rkind, rlist in (("on", on_list), ("kun", kun_list)):
                for rtext in rlist:
                    rnorm, rstem = normalize_kanji_reading(rtext)
                    if rnorm and (rkind, rnorm, rstem) not in seen_readings:
                        seen_readings.add((rkind, rnorm, rstem))
                        reading_rows.append((literal, rkind, rtext, rnorm, rstem))

            seen_meanings = set()
            for mlang, mlist in (("en", meaning_en_list), ("de", meaning_de_list)):
                for mtext in mlist:
                    mnorm = normalize_text(mtext)
                    if mnorm and (mlang, mnorm) not in seen_meanings:
                        seen_meanings.add((mlang, mnorm))
                        meaning_rows.append((literal, mlang, mtext, mnorm))
                        if use_fts5:
                            fts_rows.append((mnorm, mlang, literal))

            kanji_count += 1
            if len(kanji_rows) >= BATCH_SIZE:
                flush()
            root.clear()

        flush()
        if root is None or kanji_count == 0:
            raise CorpusError(f"No KANJIDIC2 characters found in {kanjidic_path}.")
    except (ET.ParseError, gzip.BadGzipFile, EOFError, OSError) as exc:
        raise CorpusError(
            f"Invalid KANJIDIC2 XML in {kanjidic_path}: {exc}"
        ) from exc
    finally:
        stream.close()

    return {
        "kanji_count": kanji_count,
        "header": header_info,
    }


def atomic_replace_file(src: Path, dst: Path, timeout_seconds: float = 5.0) -> None:
    """Atomically replace dst with src, retrying briefly on transient Windows locks."""
    deadline = time.monotonic() + timeout_seconds
    delay = 0.05
    while True:
        try:
            os.replace(src, dst)
            return
        except PermissionError:
            if time.monotonic() >= deadline:
                raise CorpusError(
                    f"Could not atomically replace {dst}: file is locked by another process."
                )
            time.sleep(delay)
            delay = min(delay * 1.5, 0.25)
        except OSError as exc:
            # Windows ERROR_SHARING_VIOLATION (32) / ERROR_ACCESS_DENIED (5)
            winerr = getattr(exc, "winerror", None)
            if winerr in (5, 32) and time.monotonic() < deadline:
                time.sleep(delay)
                delay = min(delay * 1.5, 0.25)
                continue
            raise CorpusError(f"Could not replace {dst}: {exc}") from exc


def build_database(jmdict_path: Path, kanjidic_path: Path, db_path: Path) -> Dict[str, Any]:
    started = time.monotonic()
    db_path = db_path.expanduser().resolve()
    db_path.parent.mkdir(parents=True, exist_ok=True)

    # Validate inputs before creating staging DB.
    for label, p in (("JMdict", jmdict_path), ("KANJIDIC2", kanjidic_path)):
        if not p.exists():
            raise CorpusError(f"{label} file not found: {p}")
        if not p.is_file():
            raise CorpusError(f"{label} path is not a regular file: {p}")

    fd, tmp_name = tempfile.mkstemp(
        dir=str(db_path.parent),
        prefix=f".{db_path.name}.build.{os.getpid()}.",
        suffix=".tmp",
    )
    os.close(fd)
    tmp_path = Path(tmp_name)

    conn: Optional[sqlite3.Connection] = None
    try:
        conn = sqlite3.connect(str(tmp_path), isolation_level=None)
        # Keep single self-contained file (no -wal/-shm sidecars) so atomic
        # os.replace cannot leave orphaned WAL files on Windows or POSIX.
        conn.execute("PRAGMA journal_mode = DELETE")
        conn.execute("PRAGMA synchronous = NORMAL")
        conn.execute("PRAGMA temp_store = MEMORY")
        conn.execute("PRAGMA foreign_keys = OFF")

        use_fts5 = has_fts5(conn)

        conn.execute("BEGIN IMMEDIATE")
        create_schema(conn, use_fts5)
        if not conn.in_transaction:
            raise CorpusError("Creating the corpus schema unexpectedly ended the import transaction.")

        jm_stats = import_jmdict(conn, jmdict_path, use_fts5)
        kd_stats = import_kanjidic2(conn, kanjidic_path, use_fts5)

        create_indexes(conn)

        built_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        meta_items = {
            "schema_version": str(SCHEMA_VERSION),
            "built_at": built_at,
            "builder": "jp_corpus.py",
            "jmdict_source": jmdict_path.name,
            "jmdict_date": jm_stats["jmdict_date"],
            "jmdict_licence": JMDICT_LICENCE,
            "kanjidic_source": kanjidic_path.name,
            "kanjidic_file_version": kd_stats["header"]["file_version"],
            "kanjidic_database_version": kd_stats["header"]["database_version"],
            "kanjidic_date": kd_stats["header"]["date_of_creation"],
            "kanjidic_licence": KANJIDIC_LICENCE,
            "word_count": str(jm_stats["word_count"]),
            "word_german_count": str(jm_stats["word_german_count"]),
            "kanji_count": str(kd_stats["kanji_count"]),
            "fts5": "1" if use_fts5 else "0",
        }
        conn.executemany(
            "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)",
            list(meta_items.items()),
        )
        conn.execute("COMMIT")
        conn.execute("PRAGMA optimize")
        conn.close()
        conn = None

        # Ensure staged DB is flushed to disk before atomic swap (Windows requires write mode for fsync).
        with open(tmp_path, "r+b") as f:
            os.fsync(f.fileno())

        atomic_replace_file(tmp_path, db_path)

        elapsed = round(time.monotonic() - started, 3)
        return {
            "ok": True,
            "db": str(db_path),
            "word_count": jm_stats["word_count"],
            "word_german_count": jm_stats["word_german_count"],
            "kanji_count": kd_stats["kanji_count"],
            "fts5": use_fts5,
            "elapsed_seconds": elapsed,
            "meta": meta_items,
        }
    except Exception:
        if conn is not None:
            try:
                conn.execute("ROLLBACK")
            except Exception:
                pass
            try:
                conn.close()
            except Exception:
                pass
        try:
            if tmp_path.exists():
                tmp_path.unlink()
        except OSError:
            pass
        raise


def open_readonly_db(db_path: Path) -> sqlite3.Connection:
    resolved = db_path.expanduser().resolve()
    if not resolved.exists():
        raise CorpusError(
            f"Offline corpus database not found: {resolved}. "
            "Build it first with JMdict and KANJIDIC2 XML files."
        )
    if not resolved.is_file():
        raise CorpusError(f"Corpus database path is not a regular file: {resolved}")
    uri = resolved.as_uri() + "?mode=ro"
    try:
        conn = sqlite3.connect(uri, uri=True, timeout=5.0)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA query_only = ON")
        conn.execute("PRAGMA busy_timeout = 5000")
        return conn
    except sqlite3.Error as exc:
        raise CorpusError(f"Could not open corpus database {resolved}: {exc}") from exc


def read_meta(conn: sqlite3.Connection) -> Dict[str, str]:
    try:
        rows = conn.execute("SELECT key, value FROM meta").fetchall()
    except sqlite3.Error as exc:
        raise CorpusError(f"Invalid or corrupt corpus database: {exc}") from exc
    meta = {row["key"]: row["value"] for row in rows}
    version = meta.get("schema_version")
    if version != str(SCHEMA_VERSION):
        raise CorpusError(
            f"Unsupported corpus schema version: {version!r} (expected {SCHEMA_VERSION}). "
            "Rebuild the corpus database."
        )
    return meta


def format_fts_query(text: str, prefix_last: bool) -> Optional[str]:
    tokens = FTS_TOKEN_RE.findall(text)
    if not tokens:
        return None
    parts: List[str] = []
    for idx, tok in enumerate(tokens):
        escaped = tok.replace('"', '""')
        if prefix_last and idx == len(tokens) - 1:
            parts.append(f'"{escaped}"*')
        else:
            parts.append(f'"{escaped}"')
    return " ".join(parts)


def escape_like(text: str) -> str:
    return text.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


def format_word_row(row: sqlite3.Row) -> Dict[str, Any]:
    return {
        "word": row["word"],
        "reading": row["reading"],
        "meaning": row["meaning"],
        "word_type": row["word_type"],
        "source": row["source"],
        "meaning_de": row["meaning_de"],
        "meaning_en": row["meaning_en"],
        "ent_seq": row["ent_seq"],
    }


def format_kanji_row(row: sqlite3.Row) -> Dict[str, Any]:
    radical = row["radical_classical"]
    grade = row["grade"]
    freq = row["frequency"]
    return {
        "word": row["literal"],
        "reading": row["reading"],
        "meaning": row["meaning"],
        "meaning_de": row["meaning_de"],
        "meaning_en": row["meaning_en"],
        "word_type": "kanji",
        "source": row["source"],
        "on": json.loads(row["on_json"]),
        "kun": json.loads(row["kun_json"]),
        "strokes": row["strokes"],
        "radical": radical,
        "radical_glyph": KANGXI_NUM_TO_GLYPH.get(radical) if radical else None,
        "grade": grade,
        "grade_label": grade_label(grade),
        "frequency": freq,
        "frequency_source": (
            "KANJIDIC2 newspaper rank (1-2500)" if freq is not None else None
        ),
    }


def search_words(
    conn: sqlite3.Connection,
    meta: Dict[str, str],
    query: str,
    limit: int,
    exact: bool,
) -> List[Dict[str, Any]]:
    raw = query.strip()
    if not raw:
        return []

    q_ja = normalize_ja(raw)
    q_txt = normalize_text(raw)
    q_kana = romaji_to_hiragana(raw)
    use_fts5 = meta.get("fts5") == "1"
    fetch_cap = max(limit * 4, 80)

    # ent_seq -> (rank, subrank, priority, word_len, ent_seq)
    ranked: Dict[int, Tuple[int, int, int, int, int]] = {}

    def record(
        ent_seq: int, rank: int, subrank: int, priority: int, word_len: int
    ) -> None:
        score = (rank, subrank, priority, word_len, ent_seq)
        prev = ranked.get(ent_seq)
        if prev is None or score < prev:
            ranked[ent_seq] = score

    # Rank 1: exact spelling / reading match (normalized Japanese and romaji->hiragana)
    exact_forms = [q_ja]
    if q_kana and q_kana != q_ja:
        exact_forms.append(q_kana)
    for form_q in exact_forms:
        rows = conn.execute(
            """
            SELECT w.ent_seq, w.priority, length(w.word) AS wlen,
                   wf.pos, CASE WHEN wf.form = ? THEN 0 ELSE 1 END AS raw_diff
            FROM word_forms wf
            JOIN words w ON w.ent_seq = wf.ent_seq
            WHERE wf.form_norm = ?
            ORDER BY raw_diff ASC, wf.pos ASC, w.priority ASC, wlen ASC, w.ent_seq ASC
            LIMIT ?
            """,
            (raw, form_q, fetch_cap),
        ).fetchall()
        for r in rows:
            record(r["ent_seq"], 1, r["raw_diff"] * 10 + min(r["pos"], 9), r["priority"], r["wlen"])

    # Rank 2: exact English or German gloss match
    rows = conn.execute(
        """
        SELECT w.ent_seq, w.priority, length(w.word) AS wlen
        FROM word_glosses wg
        JOIN words w ON w.ent_seq = wg.ent_seq
        WHERE wg.gloss_norm = ?
        ORDER BY w.priority ASC, wlen ASC, w.ent_seq ASC
        LIMIT ?
        """,
        (q_txt, fetch_cap),
    ).fetchall()
    for r in rows:
        record(r["ent_seq"], 2, 0, r["priority"], r["wlen"])

    if not exact:
        # Rank 3: prefix spelling / reading match via B-tree range scan
        for form_q in exact_forms:
            upper = next_prefix(form_q)
            if upper is not None:
                rows = conn.execute(
                    """
                    SELECT w.ent_seq, w.priority, length(w.word) AS wlen, wf.pos
                    FROM word_forms wf
                    JOIN words w ON w.ent_seq = wf.ent_seq
                    WHERE wf.form_norm >= ? AND wf.form_norm < ?
                    ORDER BY wf.pos ASC, w.priority ASC, wlen ASC, w.ent_seq ASC
                    LIMIT ?
                    """,
                    (form_q, upper, fetch_cap),
                ).fetchall()
                for r in rows:
                    record(r["ent_seq"], 3, min(r["pos"], 9), r["priority"], r["wlen"])

        # Rank 4/5: gloss token match (FTS5 when available, else indexed prefix/LIKE)
        if use_fts5:
            exact_fts = format_fts_query(q_txt, prefix_last=False)
            if exact_fts:
                try:
                    rows = conn.execute(
                        """
                        SELECT w.ent_seq, w.priority, length(w.word) AS wlen
                        FROM word_glosses_fts f
                        JOIN words w ON w.ent_seq = f.ent_seq
                        WHERE word_glosses_fts MATCH ?
                        ORDER BY w.priority ASC, wlen ASC, w.ent_seq ASC
                        LIMIT ?
                        """,
                        (exact_fts, fetch_cap),
                    ).fetchall()
                    for r in rows:
                        record(r["ent_seq"], 4, 0, r["priority"], r["wlen"])
                except sqlite3.OperationalError:
                    pass

            if len(ranked) < limit:
                prefix_fts = format_fts_query(q_txt, prefix_last=True)
                if prefix_fts and prefix_fts != exact_fts:
                    try:
                        rows = conn.execute(
                            """
                            SELECT w.ent_seq, w.priority, length(w.word) AS wlen
                            FROM word_glosses_fts f
                            JOIN words w ON w.ent_seq = f.ent_seq
                            WHERE word_glosses_fts MATCH ?
                            ORDER BY w.priority ASC, wlen ASC, w.ent_seq ASC
                            LIMIT ?
                            """,
                            (prefix_fts, fetch_cap),
                        ).fetchall()
                        for r in rows:
                            record(r["ent_seq"], 5, 0, r["priority"], r["wlen"])
                    except sqlite3.OperationalError:
                        pass
        else:
            upper = next_prefix(q_txt)
            if upper is not None:
                rows = conn.execute(
                    """
                    SELECT w.ent_seq, w.priority, length(w.word) AS wlen
                    FROM word_glosses wg
                    JOIN words w ON w.ent_seq = wg.ent_seq
                    WHERE wg.gloss_norm >= ? AND wg.gloss_norm < ?
                    ORDER BY w.priority ASC, wlen ASC, w.ent_seq ASC
                    LIMIT ?
                    """,
                    (q_txt, upper, fetch_cap),
                ).fetchall()
                for r in rows:
                    record(r["ent_seq"], 4, 0, r["priority"], r["wlen"])
            if len(ranked) < limit:
                like_pat = f"%{escape_like(q_txt)}%"
                rows = conn.execute(
                    """
                    SELECT w.ent_seq, w.priority, length(w.word) AS wlen
                    FROM word_glosses wg
                    JOIN words w ON w.ent_seq = wg.ent_seq
                    WHERE wg.gloss_norm LIKE ? ESCAPE '\\'
                    ORDER BY w.priority ASC, wlen ASC, w.ent_seq ASC
                    LIMIT ?
                    """,
                    (like_pat, fetch_cap),
                ).fetchall()
                for r in rows:
                    record(r["ent_seq"], 5, 0, r["priority"], r["wlen"])

    if not ranked:
        return []

    top_ids = [
        ent_seq
        for ent_seq, _ in sorted(ranked.items(), key=lambda kv: kv[1])[:limit]
    ]
    placeholders = ",".join("?" for _ in top_ids)
    rows = conn.execute(
        f"SELECT * FROM words WHERE ent_seq IN ({placeholders})",
        top_ids,
    ).fetchall()
    by_id = {r["ent_seq"]: r for r in rows}
    return [format_word_row(by_id[eid]) for eid in top_ids if eid in by_id]


def search_kanji(
    conn: sqlite3.Connection,
    meta: Dict[str, str],
    query: str,
    limit: int,
    exact: bool,
) -> List[Dict[str, Any]]:
    raw = query.strip()
    if not raw:
        return []

    q_ja = normalize_ja(raw)
    q_read = q_ja.replace(".", "").replace("-", "")
    q_txt = normalize_text(raw)
    q_kana = romaji_to_hiragana(raw)
    use_fts5 = meta.get("fts5") == "1"
    fetch_cap = max(limit * 4, 80)

    # literal -> (rank, subrank, freq, grade, strokes, literal)
    ranked: Dict[str, Tuple[int, int, int, int, int, str]] = {}

    def record(row: sqlite3.Row, rank: int, subrank: int = 0) -> None:
        lit = row["literal"]
        freq = row["frequency"] if row["frequency"] is not None else 999999
        grd = row["grade"] if row["grade"] is not None else 99
        stk = row["strokes"] if row["strokes"] is not None else 999
        score = (rank, subrank, freq, grd, stk, lit)
        prev = ranked.get(lit)
        if prev is None or score < prev:
            ranked[lit] = score

    # Rank 1: exact literal
    row = conn.execute(
        "SELECT * FROM kanji WHERE literal = ?", (raw,)
    ).fetchone()
    if row is not None:
        record(row, 1, 0)

    # Rank 2: exact reading (full or okurigana stem)
    read_queries = [q_read] if q_read else []
    if q_kana and q_kana != q_read:
        read_queries.append(q_kana)
    for rq in read_queries:
        rows = conn.execute(
            """
            SELECT k.literal, k.frequency, k.grade, k.strokes
            FROM kanji_readings kr
            JOIN kanji k ON k.literal = kr.literal
            WHERE kr.reading_norm = ? OR kr.reading_stem_norm = ?
            ORDER BY COALESCE(k.frequency, 999999) ASC,
                     COALESCE(k.grade, 99) ASC,
                     COALESCE(k.strokes, 999) ASC,
                     k.literal ASC
            LIMIT ?
            """,
            (rq, rq, fetch_cap),
        ).fetchall()
        for r in rows:
            record(r, 2, 0)

    # Rank 3: exact meaning
    rows = conn.execute(
        """
        SELECT k.literal, k.frequency, k.grade, k.strokes
        FROM kanji_meanings km
        JOIN kanji k ON k.literal = km.literal
        WHERE km.meaning_norm = ?
        ORDER BY COALESCE(k.frequency, 999999) ASC,
                 COALESCE(k.grade, 99) ASC,
                 COALESCE(k.strokes, 999) ASC,
                 k.literal ASC
        LIMIT ?
        """,
        (q_txt, fetch_cap),
    ).fetchall()
    for r in rows:
        record(r, 3, 0)

    if not exact:
        # Rank 4: constituent kanji in a multi-character Japanese string
        if len(raw) > 1:
            cjk_chars = dedupe_preserve([ch for ch in raw if is_cjk_ideograph(ch)])
            if cjk_chars:
                placeholders = ",".join("?" for _ in cjk_chars)
                rows = conn.execute(
                    f"SELECT literal, frequency, grade, strokes FROM kanji WHERE literal IN ({placeholders})",
                    cjk_chars,
                ).fetchall()
                order_map = {ch: idx for idx, ch in enumerate(cjk_chars)}
                for r in rows:
                    record(r, 4, order_map.get(r["literal"], 999))

        # Rank 5: prefix reading match
        for rq in read_queries:
            upper = next_prefix(rq)
            if upper is not None:
                rows = conn.execute(
                    """
                    SELECT k.literal, k.frequency, k.grade, k.strokes
                    FROM kanji_readings kr
                    JOIN kanji k ON k.literal = kr.literal
                    WHERE kr.reading_norm >= ? AND kr.reading_norm < ?
                    ORDER BY COALESCE(k.frequency, 999999) ASC,
                             COALESCE(k.grade, 99) ASC,
                             COALESCE(k.strokes, 999) ASC,
                             k.literal ASC
                    LIMIT ?
                    """,
                    (rq, upper, fetch_cap),
                ).fetchall()
                for r in rows:
                    record(r, 5, 0)

        # Rank 6/7: meaning FTS or fallback
        if use_fts5:
            exact_fts = format_fts_query(q_txt, prefix_last=False)
            if exact_fts:
                try:
                    rows = conn.execute(
                        """
                        SELECT k.literal, k.frequency, k.grade, k.strokes
                        FROM kanji_meanings_fts f
                        JOIN kanji k ON k.literal = f.literal
                        WHERE kanji_meanings_fts MATCH ?
                        ORDER BY COALESCE(k.frequency, 999999) ASC,
                                 COALESCE(k.grade, 99) ASC,
                                 COALESCE(k.strokes, 999) ASC,
                                 k.literal ASC
                        LIMIT ?
                        """,
                        (exact_fts, fetch_cap),
                    ).fetchall()
                    for r in rows:
                        record(r, 6, 0)
                except sqlite3.OperationalError:
                    pass
            if len(ranked) < limit:
                prefix_fts = format_fts_query(q_txt, prefix_last=True)
                if prefix_fts and prefix_fts != exact_fts:
                    try:
                        rows = conn.execute(
                            """
                            SELECT k.literal, k.frequency, k.grade, k.strokes
                            FROM kanji_meanings_fts f
                            JOIN kanji k ON k.literal = f.literal
                            WHERE kanji_meanings_fts MATCH ?
                            ORDER BY COALESCE(k.frequency, 999999) ASC,
                                     COALESCE(k.grade, 99) ASC,
                                     COALESCE(k.strokes, 999) ASC,
                                     k.literal ASC
                            LIMIT ?
                            """,
                            (prefix_fts, fetch_cap),
                        ).fetchall()
                        for r in rows:
                            record(r, 7, 0)
                    except sqlite3.OperationalError:
                        pass
        else:
            like_pat = f"%{escape_like(q_txt)}%"
            rows = conn.execute(
                """
                SELECT k.literal, k.frequency, k.grade, k.strokes
                FROM kanji_meanings km
                JOIN kanji k ON k.literal = km.literal
                WHERE km.meaning_norm LIKE ? ESCAPE '\\'
                ORDER BY COALESCE(k.frequency, 999999) ASC,
                         COALESCE(k.grade, 99) ASC,
                         COALESCE(k.strokes, 999) ASC,
                         k.literal ASC
                LIMIT ?
                """,
                (like_pat, fetch_cap),
            ).fetchall()
            for r in rows:
                record(r, 6, 0)

    if not ranked:
        return []

    top_lits = [
        lit for lit, _ in sorted(ranked.items(), key=lambda kv: kv[1])[:limit]
    ]
    placeholders = ",".join("?" for _ in top_lits)
    rows = conn.execute(
        f"SELECT * FROM kanji WHERE literal IN ({placeholders})",
        top_lits,
    ).fetchall()
    by_lit = {r["literal"]: r for r in rows}
    return [format_kanji_row(by_lit[lit]) for lit in top_lits if lit in by_lit]


def search_radical(
    conn: sqlite3.Connection, query: str, limit: int
) -> List[Dict[str, Any]]:
    rad_num = parse_radical_query(query)
    if rad_num is None:
        return []
    rows = conn.execute(
        """
        SELECT * FROM kanji
        WHERE radical_classical = ?
        ORDER BY COALESCE(strokes, 999) ASC,
                 COALESCE(frequency, 999999) ASC,
                 COALESCE(grade, 99) ASC,
                 literal ASC
        LIMIT ?
        """,
        (rad_num, limit),
    ).fetchall()
    return [format_kanji_row(r) for r in rows]


def run_search(
    db_path: Path, kind: str, query: str, limit: int, exact: bool
) -> Dict[str, Any]:
    if kind not in ("word", "kanji", "radical"):
        raise CorpusError(f"Unsupported search kind: {kind!r} (expected word, kanji, or radical)")
    limit = max(1, min(500, int(limit)))

    conn = open_readonly_db(db_path)
    try:
        meta = read_meta(conn)
        if kind == "word":
            results = search_words(conn, meta, query, limit, exact)
        elif kind == "kanji":
            results = search_kanji(conn, meta, query, limit, exact)
        else:
            results = search_radical(conn, query, limit)
    finally:
        conn.close()

    return {
        "ok": True,
        "kind": kind,
        "query": query,
        "exact": exact,
        "count": len(results),
        "results": results,
    }


def run_status(db_path: Path) -> Dict[str, Any]:
    conn = open_readonly_db(db_path)
    try:
        meta = read_meta(conn)
    finally:
        conn.close()

    def meta_int(key: str) -> int:
        val = meta.get(key, "0")
        return int(val) if val.isdigit() else 0

    return {
        "ok": True,
        "db": str(db_path.expanduser().resolve()),
        "schema_version": meta_int("schema_version"),
        "word_count": meta_int("word_count"),
        "word_german_count": meta_int("word_german_count"),
        "kanji_count": meta_int("kanji_count"),
        "fts5": meta.get("fts5") == "1",
        "meta": meta,
    }


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="jp_corpus.py",
        description=(
            "Build and search a local offline SQLite corpus from user-supplied "
            "EDRDG JMdict and KANJIDIC2 XML (or .gz) files. Local-only; no downloads."
        ),
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_build = sub.add_parser(
        "build",
        help="Import JMdict and KANJIDIC2 XML/.gz files into an indexed SQLite DB",
        description=(
            "Stream-parse official JMdict and KANJIDIC2 XML (or .gz) files into a "
            "staged SQLite database and atomically replace --db on success."
        ),
    )
    p_build.add_argument(
        "--jmdict",
        required=True,
        type=Path,
        help="Path to official EDRDG JMdict XML or .gz file (e.g. JMdict, JMdict_e.gz)",
    )
    p_build.add_argument(
        "--kanjidic",
        required=True,
        type=Path,
        help="Path to official EDRDG KANJIDIC2 XML or .gz file (e.g. kanjidic2.xml.gz)",
    )
    p_build.add_argument(
        "--db",
        required=True,
        type=Path,
        help="Destination SQLite database file path",
    )
    p_build.add_argument(
        "--json",
        action="store_true",
        help="Emit machine-readable JSON output",
    )

    p_search = sub.add_parser(
        "search",
        help="Search the built offline SQLite corpus",
        description=(
            "Query words (JMdict), kanji (KANJIDIC2), or classical Kangxi radicals "
            "(1-214 or Kangxi radical glyph) in read-only mode."
        ),
    )
    p_search.add_argument(
        "--db",
        required=True,
        type=Path,
        help="Path to built SQLite corpus database",
    )
    p_search.add_argument(
        "--kind",
        choices=("word", "kanji", "radical"),
        default="word",
        help="Search domain: word (default), kanji, or radical (classical Kangxi 1-214)",
    )
    p_search.add_argument(
        "--limit",
        type=int,
        default=50,
        help="Maximum number of results to return (default: 50, max: 500)",
    )
    p_search.add_argument(
        "--exact",
        action="store_true",
        help="Restrict word/kanji queries to exact matches only",
    )
    p_search.add_argument(
        "--query",
        dest="query_opt",
        default=None,
        help="Query text (alternative to positional query argument)",
    )
    p_search.add_argument(
        "--json",
        action="store_true",
        help="Emit machine-readable JSON output",
    )
    p_search.add_argument(
        "query_pos",
        nargs="?",
        default=None,
        help="Query text (use `-- <query>` if query begins with `-`)",
    )

    p_status = sub.add_parser(
        "status",
        help="Inspect metadata and entry counts of a built corpus database",
    )
    p_status.add_argument(
        "--db",
        required=True,
        type=Path,
        help="Path to built SQLite corpus database",
    )
    p_status.add_argument(
        "--json",
        action="store_true",
        help="Emit machine-readable JSON output",
    )
    return parser


def print_human_search(payload: Dict[str, Any]) -> None:
    results = payload["results"]
    if not results:
        print("No results.")
        return
    for item in results:
        reading = item.get("reading") or ""
        head = (
            f"{item['word']} [{reading}]"
            if reading and reading != item["word"]
            else item["word"]
        )
        extras: List[str] = []
        if item.get("word_type") == "kanji":
            if item.get("strokes") is not None:
                extras.append(f"{item['strokes']} strokes")
            if item.get("radical") is not None:
                glyph = item.get("radical_glyph") or ""
                extras.append(f"radical #{item['radical']} {glyph}".strip())
            if item.get("grade_label"):
                extras.append(item["grade_label"])
            if item.get("frequency") is not None:
                extras.append(f"freq #{item['frequency']}")
        elif item.get("word_type"):
            extras.append(item["word_type"])
        suffix = f" ({', '.join(extras)})" if extras else ""
        print(f"{head} — {item['meaning']}{suffix}  [{item['source']}]")


def main(argv: Optional[Sequence[str]] = None) -> int:
    configure_stdio()
    parser = build_arg_parser()
    args = parser.parse_args(argv)
    want_json = bool(getattr(args, "json", False))

    try:
        if args.command == "build":
            result = build_database(args.jmdict, args.kanjidic, args.db)
            if want_json:
                print(json.dumps(result, ensure_ascii=False))
            else:
                print(
                    f"Built {result['db']}: {result['word_count']} JMdict entries "
                    f"({result['word_german_count']} with German), "
                    f"{result['kanji_count']} KANJIDIC2 characters "
                    f"in {result['elapsed_seconds']}s."
                )
            return 0

        if args.command == "search":
            query = args.query_opt if args.query_opt is not None else (args.query_pos or "")
            result = run_search(args.db, args.kind, query, args.limit, args.exact)
            if want_json:
                print(json.dumps(result, ensure_ascii=False))
            else:
                print_human_search(result)
            return 0

        if args.command == "status":
            result = run_status(args.db)
            if want_json:
                print(json.dumps(result, ensure_ascii=False))
            else:
                print(
                    f"{result['db']}: {result['word_count']} words "
                    f"({result['word_german_count']} with German), "
                    f"{result['kanji_count']} kanji (schema v{result['schema_version']})"
                )
            return 0

        raise CorpusError(f"Unknown command: {args.command}")
    except CorpusError as exc:
        if want_json:
            print(json.dumps({"ok": False, "error": str(exc)}, ensure_ascii=False))
        else:
            print(f"Error: {exc}", file=sys.stderr)
        return 1
    except Exception as exc:
        if want_json:
            print(
                json.dumps(
                    {"ok": False, "error": f"Unexpected error: {exc}"},
                    ensure_ascii=False,
                )
            )
        else:
            print(f"Unexpected error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
