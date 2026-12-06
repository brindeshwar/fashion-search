"""Build the catalogue index: embed every image and zero-shot tag it."""

import time
from pathlib import Path

import numpy as np
import pandas as pd

from .catalog import Catalog
from .config import IMAGE_EXTENSIONS
from .core import DEVICE, embed_images, embed_texts, tag_images
from .taxonomy import ATTRIBUTES


def tag_rows(emb: np.ndarray) -> list[dict]:
    """Zero-shot tags (and their confidences) for each embedded image, one dict per image."""
    rows: list[dict] = [{} for _ in range(len(emb))]
    for attr, (labels, probs) in tag_images(emb).items():
        best = probs.argmax(1)
        for row, b, p in zip(rows, best, probs, strict=True):
            row[attr] = labels[b]
            row[f"{attr}_conf"] = round(float(p[b]), 3)
    return rows


def build_index(data_dir: Path, index_dir: Path) -> Catalog:
    """Embed and tag every photo in `data_dir` and save the index to `index_dir`.

    An empty or missing folder gives an empty index, so the app still starts and
    garments can be added from the web app ("Add yours").
    """
    data_dir.mkdir(parents=True, exist_ok=True)
    paths = sorted(p for p in data_dir.iterdir() if p.suffix.lower() in IMAGE_EXTENSIONS)
    if not paths:
        return _empty_index(data_dir, index_dir)
    print(f"Embedding {len(paths)} images on {DEVICE}...")
    t0 = time.time()
    emb = embed_images(paths)
    print(f"  done in {time.time() - t0:.1f}s, shape {emb.shape}")

    rows = [{"file": p.name} | tags for p, tags in zip(paths, tag_rows(emb), strict=True)]

    catalog = Catalog(emb, pd.DataFrame(rows), data_dir)
    catalog.save(index_dir)
    print(f"Saved index to {index_dir}")
    return catalog


def _empty_index(data_dir: Path, index_dir: Path) -> Catalog:
    # The embedding width comes from the model, so later uploads stack onto the right shape.
    dim = embed_texts(["a shirt"]).shape[1]
    columns = ["file"] + [c for attr in ATTRIBUTES for c in (attr, f"{attr}_conf")]
    catalog = Catalog(np.zeros((0, dim), np.float32), pd.DataFrame(columns=columns), data_dir)
    catalog.save(index_dir)
    print(f"No photos in {data_dir}: saved an empty index. Add garments in the app.")
    return catalog
