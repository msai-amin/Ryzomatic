"""Independent intake only. No replay labels or generated reference answers."""
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import benchmark927

QUOTAS = {"answerable":3000, "false-premise":2000, "unanswerable":2000,
          "claim":1500, "science":1000, "pdf":500}


def freeze():
    return benchmark927.freeze(QUOTAS, "frozen933.sha256")


if __name__ == "__main__":
    print(freeze())
