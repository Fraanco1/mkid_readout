#!/usr/bin/env python3
"""
Analyse demod_output.txt produced by demod_core_tb.
Each line: window_index  i_result  q_result

Usage:
    python3 scripts/plot_demod.py [path/to/demod_output.txt]
"""
import sys
import numpy as np
import matplotlib.pyplot as plt

path = sys.argv[1] if len(sys.argv) > 1 else "demod_output.txt"

data = np.loadtxt(path, comments="#")
idx = data[:, 0]
I   = data[:, 1].astype(float)
Q   = data[:, 2].astype(float)

A   = np.sqrt(I**2 + Q**2)
phi = np.degrees(np.arctan2(Q, I))

print(f"Windows : {len(idx)}")
print(f"Amp mean: {A.mean():.1f}  std: {A.std():.2f}  ({A.std()/A.mean()*100:.3f}%)")
print(f"Phase   : {phi.mean():.3f}°  std: {phi.std():.4f}°")

fig, axes = plt.subplots(3, 1, figsize=(10, 7), sharex=True)

axes[0].plot(idx, I, label="I")
axes[0].plot(idx, Q, label="Q")
axes[0].set_ylabel("Raw result")
axes[0].legend()
axes[0].grid(True)

axes[1].plot(idx, A)
axes[1].set_ylabel("Amplitude |S21| (arb)")
axes[1].set_ylim(bottom=0)
axes[1].grid(True)

axes[2].plot(idx, phi)
axes[2].set_ylabel("Phase (deg)")
axes[2].set_xlabel("Window index")
axes[2].grid(True)

plt.suptitle(f"demod_core simulation output — {path}")
plt.tight_layout()
plt.savefig("demod_output.png", dpi=150)
print("Saved demod_output.png")
plt.show()
