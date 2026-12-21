"""一行のメモを、プロジェクトの memo.md に日付つきで追記する。"""

import argparse
from datetime import date
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("text", nargs="+", help="追記する一行の文")
    args = parser.parse_args()
    text = " ".join(args.text)
    if not text.strip() or "\n" in text or "\r" in text:
        parser.error("空でない一行の文を指定してください")

    memo = Path(__file__).resolve().parent.parent / "memo.md"
    with memo.open("a+", encoding="utf-8") as stream:
        stream.seek(0)
        existing = stream.read()
        if existing and not existing.endswith("\n"):
            stream.write("\n")
        stream.write(f"{date.today().isoformat()} {text}\n")


if __name__ == "__main__":
    main()
