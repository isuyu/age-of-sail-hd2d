"""港城木料图集共用的 256 像素直纹，按板分色，避免细缝在远景断续。"""

import numpy as np


def grain():
    rng = np.random.default_rng(151)
    plank = np.arange(256) // 32
    shade = rng.uniform(-0.05, 0.05, 8)[plank]
    # 两像素缝心和两侧软边在每一行完全对齐。
    edge = np.minimum(np.arange(256) % 32, 31 - np.arange(256) % 32)
    shade -= np.where(edge == 0, 0.22, np.where(edge == 1, 0.08, 0.0))
    fibre = rng.normal(0, 0.024, (4, 128)).repeat(64, 0).repeat(2, 1)
    return shade + fibre + rng.normal(0, 0.012, (8, 256)).repeat(32, 0)
