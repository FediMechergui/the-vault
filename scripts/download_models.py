"""Download the three pinned face model assets."""
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from vault_core.face_models import download

if __name__ == "__main__":
    download()
