#!/usr/bin/env python3
"""Écrit equipe.json à partir de labo_resultats.json : les tactiques retenues pour le mode équipe.
Choix faits le 04/11 après le labo (voir labo.py) — test final combiné calculé ici."""
import json, sys
sys.path.insert(0, "/opt/billysoft/billygold")
import tactiques as T
R = json.load(open("/opt/billysoft/billygold/labo_resultats.json"))
CHOIX = {"XAUUSD": {"H4": ["range_asie", "cassure_canal", "pullback"],
                    "H1": ["cassure_canal", "range_asie", "croisement_rsi"]},
          # 15/11 : équipe Dow Jones (combinaisons testées par scratchpad combo_us30.py, mêmes règles que le labo)
          "US30": {"H1": ["cassure_ema200", "supertrend", "tendance_adx"], "H4": ["croisement_rsi", "tendance_adx"]}}
# 04/11 après-midi : objectifs rapprochés à 3xATR en 1 h (Billy trouvait les objectifs trop loin ; test combiné 17 % -> 25 %, DD 7,2 -> 5,0)
OBJECTIF = {("XAUUSD", "H1", "range_asie"): 3, ("XAUUSD", "H1", "cassure_canal"): 3}
TEST = {"XAUUSD": {"H4": {"rend": 22.1, "dd": 5.4, "n": 224}, "H1": {"rend": 25.2, "dd": 5.0, "n": 438}},
        "US30": {"H1": {"rend": 20.5, "dd": 4.7, "n": 146}, "H4": {"rend": 9.1, "dd": 4.0, "n": 58}}}
out = {}
for sym, tfs in CHOIX.items():
    for tf, ids in tfs.items():
        membres = []
        for f in ids:
            r = R[sym][tf][f]
            membres.append({"id": f, "nom": T.COURTS[f], "description": T.EXPLICATIONS.get(f, r["nom"]),
                            "params": r["params"], "sl": r["sl"], "tp": OBJECTIF.get((sym, tf, f), r["tp"]), "trail": r["trail"],
                            "magic": T.MAGICS[f], "test": {k: r["test"][k] for k in ("rend", "dd", "n", "reus", "pf")}})
        out.setdefault(sym, {})[tf] = {"membres": membres, "test": TEST[sym][tf]}
SORTIE = sys.argv[1] if len(sys.argv) > 1 else "/opt/billysoft/billygold/equipe.json"
json.dump(out, open(SORTIE, "w"), indent=1, ensure_ascii=False)
print(json.dumps(out, ensure_ascii=False)[:1500])
