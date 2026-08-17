#!/usr/bin/env python3
"""Barrido de potencia optica con promediado disparado por flanco.

En vez de plegar contra una frecuencia de modulacion estimada (que se
desalinea y emborrona los flancos), detecta cada flanco de bajada en el
tiempo y apila ventanas alrededor de cada uno, como el promediado de un
osciloscopio. Sobre el promedio ajusta la exponencial y saca tau.

Uso
---
    # una sola medicion, para mirar en detalle
    python sweep_potencia.py carpeta/ --detalle 1Res5_082_191_000HzPot20_017.npz

    # todas, resumen vs atenuacion
    python sweep_potencia.py carpeta/ --out barrido.png --csv barrido.csv
"""

import argparse
import re
import sys
from pathlib import Path

import numpy as np
import matplotlib.pyplot as plt
from scipy.optimize import curve_fit
from scipy.signal import iirnotch, filtfilt, welch

RE_POT = re.compile(r"Pot(\d+)(?:_(\d+))?", re.IGNORECASE)
RE_RES = re.compile(r"Res([\d_]+)Hz", re.IGNORECASE)
RE_REP = re.compile(r"^(\d+)Res", re.IGNORECASE)


def parse_nombre(path):
    s = path.stem
    m = RE_POT.search(s)
    if not m:
        return None
    aten = float(f"{m.group(1)}.{m.group(2)}") if m.group(2) else float(m.group(1))
    m2 = RE_RES.search(s)
    fres = float(m2.group(1).replace("_", "")) if m2 else np.nan
    m3 = RE_REP.match(s)
    return {"aten_dB": aten, "f_res_Hz": fres, "rep": int(m3.group(1)) if m3 else 0}


# --------------------------------------------------------------------------

def limpia(s):
    """Reemplaza por interpolacion las muestras con |A| anomala (corrupcion
    de cache: I o Q pisados con ceros)."""
    a = np.abs(s)
    med = np.median(a)
    malo = (a < 0.5 * med) | (a > 2.0 * med)
    if malo.any() and not malo.all():
        idx = np.arange(len(s))
        bien = ~malo
        s = s.copy()
        s.real = np.interp(idx, idx[bien], s.real[bien])
        s.imag = np.interp(idx, idx[bien], s.imag[bien])
    return s, int(malo.sum())


def detecta_spur(x, fs, fmin=800.0, fmax=3000.0):
    """Fundamental del espurio conmutado. Afina con interpolacion parabolica
    porque deriva entre mediciones y un notch de Q alto tiene que ir centrado."""
    f, P = welch(x, fs, nperseg=min(len(x), 1 << int(np.log2(max(len(x), 8) / 4))))
    m = (f > fmin) & (f < fmax)
    if not m.any():
        return None
    i = int(np.argmax(P[m]) + np.flatnonzero(m)[0])
    if 0 < i < len(P) - 1:
        a, b, c = (np.log(P[i-1] + 1e-30), np.log(P[i] + 1e-30),
                   np.log(P[i+1] + 1e-30))
        den = a - 2 * b + c
        dl = float(np.clip(0.5 * (a - c) / den, -0.5, 0.5)) if den else 0.0
    else:
        dl = 0.0
    return float(f[i] + dl * (f[1] - f[0]))


def peine(x, fs, f0, nharm, q):
    """Notchea f0 y sus armonicos."""
    y = x.copy()
    for k in range(1, nharm + 1):
        fk = f0 * k
        if fk < fs / 2 * 0.95:
            b, a = iirnotch(fk, Q=q, fs=fs)
            y = filtfilt(b, a, y)
    return y


def suaviza(x, n):
    if n < 2:
        return x
    return np.convolve(x, np.ones(n) / n, mode="same")


def flancos(y, n_suave=15, sep_min=50, hist=0.4):
    """Disparador Schmitt: dos umbrales separados por 'hist' del rango, para
    que el ruido no genere cruces multiples en cada transicion. Devuelve los
    indices refinados al cruce del umbral medio."""
    ys = suaviza(y, n_suave)
    lo, hi = np.percentile(ys, 5), np.percentile(ys, 95)
    med = 0.5 * (lo + hi)
    d = 0.5 * hist * (hi - lo)
    thr_hi, thr_lo = med + d, med - d

    baja, sube = [], []
    estado = 1 if ys[0] > med else 0
    for i in range(1, len(ys)):
        if estado == 1 and ys[i] < thr_lo:
            baja.append(i)
            estado = 0
        elif estado == 0 and ys[i] > thr_hi:
            sube.append(i)
            estado = 1

    def refina(idx, subiendo):
        """Retrocede desde el disparo hasta el cruce del umbral medio."""
        out = []
        for i in idx:
            j = i
            while j > 0 and ((ys[j] < med) if not subiendo else (ys[j] > med)):
                j -= 1
            out.append(j)
        return out

    def filtra(idx):
        out = []
        for i in idx:
            if not out or i - out[-1] >= sep_min:
                out.append(int(i))
        return np.array(out, int)

    def dedupe(idx):
        """Segunda pasada con separacion adaptativa: descarta los disparos
        que caen mucho mas juntos que el espaciado tipico. Se autoajusta a la
        frecuencia de modulacion sin tener que saberla de antemano."""
        if len(idx) < 4:
            return idx
        med = np.median(np.diff(idx))
        out = [int(idx[0])]
        for i in idx[1:]:
            if i - out[-1] >= 0.5 * med:
                out.append(int(i))
        return np.array(out, int)

    return (dedupe(filtra(refina(baja, False))),
            dedupe(filtra(refina(sube, True))))


def apila(y, edges, n_pre, n_post):
    """Promedia ventanas [-n_pre, +n_post] alrededor de cada flanco."""
    trozos = [y[i - n_pre: i + n_post] for i in edges
              if i - n_pre >= 0 and i + n_post <= len(y)]
    if not trozos:
        return None, None, 0
    M = np.vstack(trozos)
    return M.mean(axis=0), M.std(axis=0) / np.sqrt(len(M)), len(M)


def _expo(t, y0, A, tau):
    return y0 + A * np.exp(-t / tau)


def ajusta_expo(t, y, tau0):
    p0 = [y[-1], y[0] - y[-1], tau0]
    try:
        p, cov = curve_fit(_expo, t, y, p0=p0, maxfev=40000)
        return p, np.sqrt(np.abs(np.diag(cov)))
    except Exception:
        return None, None


def procesa(path, args):
    d = np.load(path, allow_pickle=False)
    t = d["t"]
    freqs = np.atleast_1d(d["freqs"])
    s21 = d["i"] + 1j * d["q"]
    if s21.ndim == 1:
        s21 = s21[:, None]
    if args.trim:
        t, s21 = t[:-args.trim], s21[:-args.trim]

    s = s21[:, args.channel]
    s, n_malas = limpia(s)
    s = s * np.exp(-1j * np.angle(s.mean()))
    dt = t[1] - t[0]

    ph_raw = np.degrees(np.angle(s))
    am_raw = 20 * np.log10(np.abs(s) + 1e-30)
    ph, am = ph_raw, am_raw

    # El espurio es mas grande que el escalon, asi que SIEMPRE se notchea una
    # copia para disparar los flancos: sin eso el detector se engancha con el
    # diente de sierra. --sin-notch excluye el filtro de los datos que se
    # miden, no del detector.
    f_spur = args.fspur if args.fspur else detecta_spur(ph_raw, 1.0 / dt,
                                                        args.fmin, args.fmax)
    ph_det = ph_raw
    if f_spur:
        ph_det = peine(ph_raw, 1.0 / dt, f_spur, args.nharm, args.q)
        if not args.sin_notch:
            ph = ph_det
            am = peine(am_raw, 1.0 / dt, f_spur, args.nharm, args.q)

    # parametros de deteccion en tiempo, no en muestras: asi no dependen de acc_len
    n_suave = args.suave if args.suave else max(int(args.suave_us * 1e-6 / dt), 3)
    n_sep = args.sepmin if args.sepmin else max(int(args.sepmin_us * 1e-6 / dt), 5)
    i_baja, i_sube = flancos(ph_det, n_suave, n_sep, args.hist)
    if len(i_baja) < 2:
        raise ValueError(f"solo {len(i_baja)} flancos de bajada")
    f_mod = len(i_baja) / (t[-1] - t[0])
    if f_mod > args.fmod_max:
        raise ValueError(
            f"{len(i_baja)} flancos = {f_mod:.0f} Hz, demasiados para una "
            f"modulacion optica. El detector se engancho con el espurio: "
            f"revisá el notch. Espurio detectado: {f_spur}. Probá ampliar "
            f"--fmin/--fmax, fijarlo con --fspur, o subir --suave-us. Si la "
            f"modulacion realmente es asi de rapida, subi --fmod-max")

    n_pre = max(int(args.pre_ms * 1e-3 / dt), 5)
    n_post = max(int(args.post_ms * 1e-3 / dt), 20)

    ph_b, ph_b_e, n_b = apila(ph, i_baja, n_pre, n_post)
    am_b, _, _ = apila(am, i_baja, n_pre, n_post)
    ph_s, _, _ = apila(ph, i_sube, n_pre, n_post)
    if ph_b is None:
        raise ValueError("ninguna ventana entera alrededor de un flanco")

    tw = (np.arange(len(ph_b)) - n_pre) * dt

    antes = slice(0, max(n_pre - 3, 1))
    despues = slice(len(ph_b) - max(n_post // 3, 5), len(ph_b))
    dphi = float(np.mean(ph_b[antes]) - np.mean(ph_b[despues]))
    damp = float(np.mean(am_b[antes]) - np.mean(am_b[despues]))
    ruido = float(np.std(ph_b[antes]))

    j0 = n_pre + 1
    res = {}
    for nombre, curva in (("bajada", ph_b), ("subida", ph_s)):
        if curva is None:
            res[nombre] = (np.nan, np.nan, None, None)
            continue
        y = curva[j0:]
        x = tw[j0:] - tw[j0]
        if args.fitwin_us:
            # ventana fija: no depende del resultado, no hay realimentacion
            n2 = int(np.clip(args.fitwin_us * 1e-6 / dt, 6, len(x)))
            p, e = ajusta_expo(x[:n2], y[:n2], tau0=args.tau0_us * 1e-6)
        else:
            p, e = ajusta_expo(x, y, tau0=args.tau0_us * 1e-6)
            if p is not None and 0 < p[2] < x[-1]:
                n2 = int(np.clip(6 * p[2] / dt, 10, len(x)))
                p2, e2 = ajusta_expo(x[:n2], y[:n2], tau0=p[2])
                if p2 is not None and p2[2] > 0:
                    p, e = p2, e2
        if p is None or not np.isfinite(p[2]) or p[2] <= 0:
            res[nombre] = (np.nan, np.nan, None, None)
        else:
            res[nombre] = (float(p[2]), float(e[2]), p, x)

    return {
        "f_IF_Hz": float(freqs[args.channel]), "dt_s": dt,
        "n_flancos": n_b, "n_malas": n_malas,
        "dphi_deg": dphi, "damp_dB": damp, "ruido_deg": ruido,
        "snr": abs(dphi) / ruido if ruido else np.nan,
        "tau_bajada_s": res["bajada"][0], "tau_bajada_err_s": res["bajada"][1],
        "tau_subida_s": res["subida"][0], "tau_subida_err_s": res["subida"][1],
        "f_mod_Hz": f_mod, "f_spur_Hz": f_spur, "notcheado": not args.sin_notch,
        "_t": t, "_ph": ph, "_ph_raw": ph_raw, "_tw": tw,
        "_phb": ph_b, "_phb_e": ph_b_e, "_amb": am_b,
        "_fit_b": res["bajada"][2], "_xfit_b": res["bajada"][3], "_j0": j0,
    }


# --------------------------------------------------------------------------

def figura_detalle(r, nombre, loglin=False):
    nfil = 4 if loglin else 3
    fig, ax = plt.subplots(nfil, 1, figsize=(11, 3.3 * nfil))

    n = min(len(r["_t"]), int(0.06 / r["dt_s"]))
    ax[0].plot(r["_t"][:n] * 1e3, r["_ph_raw"][:n], lw=0.6, color="tomato",
               alpha=0.35, label="crudo")
    ax[0].plot(r["_t"][:n] * 1e3, r["_ph"][:n], lw=1.0, color="darkred",
               label="notcheado" if r["notcheado"] else "medido (sin notch)")
    ax[0].legend(fontsize=8)
    sp = f"  |  espurio {r['f_spur_Hz']:.1f} Hz" if r["f_spur_Hz"] else ""
    ax[0].set(xlabel="t (ms)", ylabel="fase (deg)",
              title=f"{nombre} — {n*r['dt_s']*1e3:.0f} ms{sp}")
    ax[0].grid(alpha=0.4)

    ax[1].plot(r["_tw"] * 1e3, r["_phb"], lw=1.2, color="darkred",
               label=f"promedio de {r['n_flancos']} flancos")
    if r["_phb_e"] is not None:
        ax[1].fill_between(r["_tw"] * 1e3, r["_phb"] - r["_phb_e"],
                           r["_phb"] + r["_phb_e"], color="darkred", alpha=0.25)
    ax[1].axvline(0, color="0.6", lw=0.8, ls="--")
    ax[1].set(xlabel="t desde el flanco (ms)", ylabel="fase (deg)",
              title="Flanco de bajada promediado")
    ax[1].legend(fontsize=8)
    ax[1].grid(alpha=0.4)

    p, x = r["_fit_b"], r["_xfit_b"]
    if p is not None:
        nz = int(np.clip(8 * p[2] / r["dt_s"], 20, len(x)))
        ax[2].plot(x[:nz] * 1e6, r["_phb"][r["_j0"]:][:nz], "o", ms=3,
                   color="darkred", label="datos")
        xf = np.linspace(0, x[nz - 1], 400)
        ax[2].plot(xf * 1e6, _expo(xf, *p), "-", color="navy", lw=1.5,
                   label=f"τ = {p[2]*1e6:.1f} µs")
        ax[2].axhline(p[0], color="0.6", lw=0.8, ls=":")
        ax[2].set(xlabel="t desde el flanco (µs)", ylabel="fase (deg)",
                  title="Ajuste exponencial")
        ax[2].legend(fontsize=9)
    else:
        ax[2].text(0.5, 0.5, "el ajuste no convergio", ha="center",
                   transform=ax[2].transAxes)
    ax[2].grid(alpha=0.4)

    if loglin and p is not None:
        y = r["_phb"][r["_j0"]:] - p[0]
        sg = np.sign(p[1])
        yy = sg * y
        m = yy > 0
        nz2 = int(np.clip(10 * p[2] / r["dt_s"], 20, len(x)))
        mm = m[:nz2]
        ax[3].semilogy(x[:nz2][mm] * 1e6, yy[:nz2][mm], "o", ms=3,
                       color="darkred", label="datos")
        ax[3].semilogy(x[:nz2] * 1e6, abs(p[1]) * np.exp(-x[:nz2] / p[2]), "-",
                       color="navy", lw=1.2, label=f"exp, τ={p[2]*1e6:.1f} µs")
        ax[3].set(xlabel="t desde el flanco (µs)", ylabel="|φ − φ∞| (deg)",
                  title="Log-lineal: si los datos son rectos, es exponencial pura")
        ax[3].legend(fontsize=9)
        ax[3].grid(alpha=0.4, which="both")

    fig.tight_layout()
    return fig


def parse_args():
    p = argparse.ArgumentParser(description="Barrido de potencia optica")
    p.add_argument("carpeta")
    p.add_argument("--detalle", type=str, default=None, metavar="ARCHIVO",
                   help="Grafica en detalle un solo archivo y sale")
    p.add_argument("--channel", type=int, default=0)
    p.add_argument("--trim", type=int, default=2048)
    p.add_argument("--pre-ms", type=float, default=1.0)
    p.add_argument("--post-ms", type=float, default=4.0)
    p.add_argument("--suave", type=int, default=None,
                   help="Suavizado en MUESTRAS (pisa a --suave-us)")
    p.add_argument("--sepmin", type=int, default=None,
                   help="Separacion minima en MUESTRAS (pisa a --sepmin-us)")
    p.add_argument("--suave-us", type=float, default=150.0,
                   help="Suavizado en us, solo para detectar flancos")
    p.add_argument("--sepmin-us", type=float, default=400.0,
                   help="Separacion minima entre flancos, en us")
    p.add_argument("--hist", type=float, default=0.4,
                   help="Histeresis del Schmitt, fraccion del rango (default 0.4)")
    p.add_argument("--tau0-us", type=float, default=50.0)
    p.add_argument("--fitwin-us", type=float, default=None,
                   help="Ventana de ajuste FIJA en us. Sin esto la ventana es "
                        "6*tau, o sea depende del resultado y puede derivar")
    p.add_argument("--loglin", action="store_true",
                   help="Agrega log(phi - phi_inf) vs t: recta = exponencial pura")
    p.add_argument("--sin-notch", action="store_true",
                   help="NO notchear el espurio (por defecto si se notchea)")
    p.add_argument("--fspur", type=float, default=None,
                   help="Fuerza la fundamental del espurio en Hz")
    p.add_argument("--fmin", type=float, default=800.0)
    p.add_argument("--fmax", type=float, default=3000.0)
    p.add_argument("--nharm", type=int, default=24)
    p.add_argument("--q", type=float, default=50.0)
    p.add_argument("--fmod-max", type=float, default=2000.0,
                   help="Corta si detecta mas flancos que esto, en Hz. Solo es "
                        "una red de seguridad contra engancharse con el espurio")
    p.add_argument("--csv", type=str, default=None)
    p.add_argument("--out", type=str, default=None)
    return p.parse_args()


def main():
    args = parse_args()
    carpeta = Path(args.carpeta)
    if not carpeta.is_dir():
        sys.exit(f"error: {carpeta} no es una carpeta")

    if args.detalle:
        f = carpeta / args.detalle
        if not f.exists():
            sys.exit(f"error: no existe {f}")
        r = procesa(f, args)
        print(f"{f.name}")
        print(f"  dt={r['dt_s']*1e6:.1f} µs   {r['n_flancos']} flancos "
              f"promediados ({r['f_mod_Hz']:.1f} Hz)   "
              f"{r['n_malas']} muestras corruptas interpoladas")
        if r["f_spur_Hz"]:
            uso = "datos + disparo" if r["notcheado"] else "solo el disparo"
            print(f"  espurio en {r['f_spur_Hz']:.2f} Hz, notch aplicado a "
                  f"{uso} ({args.nharm} armonicos, Q={args.q:.0f})")
        print(f"  Δφ    = {r['dphi_deg']:+.4f} deg")
        print(f"  Δ|S21|= {r['damp_dB']:+.4f} dB")
        print(f"  ruido = {r['ruido_deg']:.4f} deg   SNR = {r['snr']:.1f}")
        if np.isfinite(r["tau_bajada_s"]):
            print(f"  τ bajada = {r['tau_bajada_s']*1e6:.2f} ± "
                  f"{r['tau_bajada_err_s']*1e6:.2f} µs "
                  f"({r['tau_bajada_s']/r['dt_s']:.1f} muestras)")
        fig = figura_detalle(r, f.name, args.loglin)
        if args.out:
            fig.savefig(args.out, dpi=150)
            print(f"  → {args.out}")
        else:
            plt.show()
        return

    filas = []
    print(f"{'archivo':<40} {'aten':>7} {'Δφ':>9} {'Δ|S21|':>9} "
          f"{'τ_baj':>10} {'N':>4} {'SNR':>7}")
    print("-" * 92)
    for f in sorted(carpeta.glob("*.npz")):
        meta = parse_nombre(f)
        if meta is None:
            continue
        try:
            r = procesa(f, args)
        except Exception as e:
            print(f"{f.name:<40}   ERROR: {e}")
            continue
        r.update(meta)
        r["archivo"] = f.name
        filas.append(r)
        print(f"{f.name:<40} {r['aten_dB']:>7.3f} {r['dphi_deg']:>8.4f}° "
              f"{r['damp_dB']:>8.4f}dB {r['tau_bajada_s']*1e6:>9.2f}µs "
              f"{r['n_flancos']:>4d} {r['snr']:>7.1f}")

    if not filas:
        sys.exit("No se proceso ningun archivo.")

    atens = np.array([r["aten_dB"] for r in filas])
    unicas = np.unique(atens)
    g = {}
    for k in ("dphi_deg", "damp_dB", "tau_bajada_s", "snr"):
        v = np.array([r[k] for r in filas], float)
        g[k] = np.array([np.nanmean(v[atens == a]) for a in unicas])
        g[k + "_sd"] = np.array([np.nanstd(v[atens == a]) for a in unicas])

    ok = np.isfinite(g["dphi_deg"]) & (np.abs(g["dphi_deg"]) > 0)
    c = None
    if ok.sum() >= 2:
        c = np.polyfit(unicas[ok], np.log10(np.abs(g["dphi_deg"][ok])), 1)
        print(f"\nΔφ vs atenuacion: {c[0]*10:+.3f} decadas cada 10 dB "
              f"(lineal = -1.000)")

    if args.csv:
        cols = ["archivo", "aten_dB", "rep", "f_res_Hz", "f_IF_Hz", "n_flancos",
                "dphi_deg", "damp_dB", "ruido_deg", "snr",
                "tau_bajada_s", "tau_bajada_err_s", "tau_subida_s"]
        with open(args.csv, "w") as fh:
            fh.write(",".join(cols) + "\n")
            for r in filas:
                fh.write(",".join(str(r.get(c_, "")) for c_ in cols) + "\n")
        print(f"  csv → {args.csv}")

    fig, ax = plt.subplots(2, 2, figsize=(12, 8))

    def eb(a, k, ylab, tit, esc=1.0, log=False):
        a.errorbar(unicas, np.abs(g[k]) * esc, yerr=g[k + "_sd"] * esc,
                   fmt="o-", ms=4, capsize=3, lw=1)
        a.set(xlabel="atenuacion de fibra (dB)", ylabel=ylab, title=tit)
        if log:
            a.set_yscale("log")
        a.grid(alpha=0.4)
        a.invert_xaxis()

    eb(ax[0, 0], "dphi_deg", "|Δφ| (deg)", "Escalon de fase", log=True)
    eb(ax[0, 1], "damp_dB", "|Δ|S21|| (dB)", "Escalon de amplitud", log=True)
    eb(ax[1, 0], "tau_bajada_s", "τ (µs)", "Tiempo de decaimiento", esc=1e6)
    eb(ax[1, 1], "snr", "|Δφ| / ruido", "Relacion senal-ruido", log=True)

    if c is not None:
        xr = np.linspace(unicas.min(), unicas.max(), 10)
        ax[0, 0].plot(xr, 10 ** np.polyval(c, xr), "--", color="gray", lw=1,
                      label=f"{c[0]*10:.2f} dec/10dB")
        ax[0, 0].plot(xr, 10 ** np.polyval([-0.1, c[1]], xr), ":",
                      color="crimson", lw=1, label="lineal (-1)")
        ax[0, 0].legend(fontsize=8)

    fig.suptitle(carpeta.name, fontsize=11)
    fig.tight_layout()
    if args.out:
        fig.savefig(args.out, dpi=150)
        print(f"  figura → {args.out}")
    else:
        plt.show()


if __name__ == "__main__":
    main()