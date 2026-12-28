#!/usr/bin/env python3
"""Write a draft-head vocabulary for English, code and one more Latin-script language.

    python tools/draft_vocab_mix.py tokenizer.json words.txt out.bin [--low 98304] [--specials 247000:248320]

The file holds little-endian int32 token ids in ascending order, as `--mtp-draft-vocab` reads it. It keeps:
  - the first `--low` ids, less those with letters of another script (Chinese, Cyrillic, ...);
  - every id the tokenizer uses to write the words of `words.txt` (one "word count" a line, most frequent first),
    alone or after a space, in lower case and capitalized;
  - the ids of the upper range that hold no letters (punctuation, symbols, emoji);
  - the special tokens.
The subset only limits what the drafter can propose. The model still checks every token against its full vocabulary.
Needs the `tokenizers` package and a Hugging Face tokenizer.json.
"""
import argparse
import struct
import unicodedata

LATIN = {"LATIN", "GREEK", "FEMININE", "MASCULINE", "MICRO"}


def foreign(text):
    scripts = {unicodedata.name(c, "?").split()[0] for c in text if c.isalpha()}
    return "\ufffd" not in text and bool(scripts - LATIN)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("tokenizer")
    ap.add_argument("words")
    ap.add_argument("out")
    ap.add_argument("--low", type=int, default=98304)
    ap.add_argument("--specials", default="247000:248320", help="first:end of the special ids (Qwen4)")
    a = ap.parse_args()
    from tokenizers import Tokenizer

    tk = Tokenizer.from_file(a.tokenizer)
    sp0, sp1 = map(int, a.specials.split(":"))
    keep = {i for i in range(a.low) if not foreign(tk.decode([i]))}
    words = set()
    with open(a.words, encoding="utf-8") as f:
        for line in f:
            if not line.strip():
                continue
            w = line.split()[0]
            for form in (w, " " + w, w.capitalize(), " " + w.capitalize()):
                words.update(i for i in tk.encode(form, add_special_tokens=False).ids if a.low <= i < sp0)
    symbols = set()
    for i in range(a.low, sp0):
        text = tk.decode([i])
        if "\ufffd" not in text and not any(c.isalpha() for c in text):
            symbols.add(i)
    ids = sorted(keep | words | symbols | set(range(sp0, sp1)))
    with open(a.out, "wb") as f:
        f.write(struct.pack("<%di" % len(ids), *ids))
    print(f"{len(ids)} ids: {len(keep)} low, {len(words)} from the word list, {len(symbols)} symbols, {sp1 - sp0} special")


if __name__ == "__main__":
    main()
