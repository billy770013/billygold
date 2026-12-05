# Guide d'installation

Deux versions, deux chapitres. Prends celui qui te concerne.

- [🖥️ Version PC (Windows)](#pc) — la plus simple, commence par là
- [📱 Version iPhone](#ios) — à faire **après** la version PC
- [🔌 Brancher MetaTrader 5](#mt5)
- [❓ Ça ne marche pas](#depannage)

> [!CAUTION]
> Lis [AVERTISSEMENT.md](AVERTISSEMENT.md) avant de brancher un compte.
> Le trading automatique fait perdre de l'argent à la plupart de ceux qui
> s'y essaient.

---

<a name="pc"></a>

## 🖥️ Version PC (Windows)

### Ce qu'il te faut

**Python.** C'est tout. [python.org/downloads](https://www.python.org/downloads/)

> [!IMPORTANT]
> Pendant l'installation de Python, coche **« Add python.exe to PATH »**, en
> bas de la première fenêtre. C'est la case que tout le monde oublie, et sans
> elle rien ne marchera.

### Le plus simple : deux clics

**1.** Ouvre le dossier `version-pc`.

**2.** Double-clique **`LANCER.bat`**.

C'est tout. Le tableau de bord s'ouvre dans ton navigateur, sur
`http://127.0.0.1:8772`. Rien n'est installé à part les dépendances Python,
et **aucun fichier `.exe` n'est créé** — donc aucun antivirus ne s'en mêlera.

Pour arrêter : ferme la fenêtre noire.

### Les trois lanceurs

| Fichier | Quand l'utiliser |
|---|---|
| **`LANCER.bat`** | **Commence par celui-là.** Démarre tout de suite |
| `LANCER-POUR-IPHONE.bat` | Pareil, mais joignable depuis ton iPhone (voir plus bas) |
| `CONSTRUIRE.bat` | Fabrique `BillyGold.exe`, si tu veux une icône à double-cliquer |

### Si tu veux quand même un `.exe`

Double-clique **`CONSTRUIRE.bat`** : il fabrique `BillyGold.exe` à côté, en
une à trois minutes.

> [!WARNING]
> **Ton antivirus risque de supprimer cet exe.** C'est arrivé pendant nos
> essais, sur une machine ordinaire. Les exécutables fabriqués par PyInstaller
> déclenchent beaucoup de faux positifs : l'antivirus ne reconnaît pas le
> programme, pas son contenu. Si l'exe disparaît tout seul après sa
> construction, c'est ça — utilise `LANCER.bat`, qui ne crée aucun exe et fait
> exactement la même chose.

> **Pourquoi aucun `.exe` n'est distribué sur GitHub ?** Parce qu'un
> exécutable téléchargé, personne ne peut savoir ce qu'il contient, et les
> antivirus s'en méfient à juste titre. Ici tu lis tout avant de lancer quoi
> que ce soit, et c'est ta machine qui fabrique ton exe.

### En ligne de commande

```
cd version-pc
python lanceur.py
```

### L'écran est vide, avec une liste d'étapes

C'est normal : le robot n'a pas encore tourné. Fais-les **dans cet ordre**, il
compte :

```
1.  récupérer l'historique   python robot/recup_rapide.py
2.  tester sur le passé      python robot/backtest.py
3.  suivre en direct         python robot/papier.py      (argent fictif)
4.  brancher un compte DÉMO  (chapitre suivant)
```

> [!TIP]
> Ne saute pas 2 et 3. Elles ne coûtent rien, ne risquent rien, et
> t'apprendront plus sur la stratégie que n'importe quel tableau de chiffres.

---

<a name="ios"></a>

## 📱 Version iPhone

L'app **n'est pas un robot** : c'est une télécommande. Elle affiche et pilote
un robot qui tourne ailleurs — sur ton PC, ou sur un serveur. **Installe donc
la version PC d'abord**, sinon l'app n'aura rien à afficher.

### Ce qu'il te faut

- un Mac avec **Xcode**, ou **[xtool](https://github.com/xtool-org/xtool)** sur
  Linux/Windows
- **[XcodeGen](https://github.com/yonaskolb/XcodeGen)** (`brew install xcodegen`)
- un identifiant Apple — un compte gratuit suffit pour installer sur **ton**
  iPhone

### 1. Dis à l'app où trouver ton robot

```bash
cd version-ios
cp App/Secret.exemple.swift App/Secret.swift
```

Ouvre `App/Secret.swift` et mets l'adresse de ton serveur.

#### 🏠 Tu n'as pas de serveur en ligne ? Tu n'en as pas besoin.

Ton PC fera le serveur. Double-clique **`LANCER-POUR-IPHONE.bat`** dans
`version-pc`. (En ligne de commande : `set BG_RESEAU=1` puis
`python lanceur.py`.)

Le PC affiche alors son adresse :

```
Ouvert au reseau local : http://192.168.1.42:8772
```

Recopie **cette adresse** dans `Secret.swift`. L'iPhone et le PC doivent être
sur le **même Wi-Fi**.

> [!WARNING]
> `BG_RESEAU=1` rend le tableau de bord accessible à tout ce qui est sur ton
> réseau. Chez toi c'est sans conséquence. Sur le Wi-Fi d'un hôtel, d'un café
> ou d'une entreprise, ne le fais pas : la page ne demande pas de mot de passe.
>
> Si le PC ne répond pas depuis l'iPhone, c'est le pare-feu Windows : il
> demande l'autorisation au premier lancement, réponds **Autoriser** pour les
> réseaux privés.

#### ☁️ Tu as un serveur ?

Mets son adresse en `https://`, sans barre oblique à la fin. Le fichier
`version-pc/billygold.service` est un exemple de service systemd.

### 2. Mets tes identifiants Apple

Dans `project.yml`, remplace `com.exemple` par un identifiant à toi
(`com.tonnom` par exemple).

Dans `Partage/BillyGoldPartage.swift`, remplace `TONEQUIPE.TONPREFIXE` par ton
identifiant d'équipe Apple — il est sur
[developer.apple.com](https://developer.apple.com/account), en haut à droite.

### 3. Compile

```bash
xcodegen generate     # fabrique le projet Xcode
open BillyGold.xcodeproj
```

Dans Xcode : choisis ton iPhone, puis ▶. Avec un compte gratuit, l'app est
valable 7 jours ; il suffit de la réinstaller.

Avec xtool :

```bash
xtool dev build
```

---

<a name="mt5"></a>

## 🔌 Brancher MetaTrader 5

MetaTrader 5 **ne tourne que sous Windows**. C'est pour ça que la version PC
est la plus directe : le robot, le pont et le tableau de bord sont sur la même
machine.

1. Installe **MetaTrader 5** et ouvre un compte **démo** chez ton courtier.
2. Dans MT5 : *Outils → Options → Expert Advisors* → coche
   **« Autoriser le trading automatique »**.
3. Ouvre `version-pc/pont_mt5_windows/mt5_pont.py` et remplis :

```python
COMPTE, SERVEUR, MDP = 12345678, "MonCourtier-Demo", "mon_mot_de_passe"
SYMBOLE = "XAUUSD"
MODE = "dry"          # il écrit ce qu'il ferait, sans rien envoyer
COMPTE_REEL = False   # il refuse un compte réel
```

4. Lance-le : `python pont_mt5_windows/mt5_pont.py`

Laisse `MODE = "dry"` plusieurs jours. Lis ce qu'il dit qu'il aurait fait.
Quand tu es d'accord avec lui, passe à `"confirmation"`, puis à `"auto"`.

> [!CAUTION]
> **Le compte réel.** Il est possible, jamais par défaut : `COMPTE_REEL = True`
> pour l'or, `COMPTE_REEL_BTC=1` pour le bitcoin. Avant d'y toucher, règle les
> plafonds en euros dans le tableau de bord, et n'engage qu'une somme que tu
> peux perdre en entier sans que ça change ta vie.

---

<a name="depannage"></a>

## ❓ Ça ne marche pas

| Ce que tu vois | Ce qui se passe |
|---|---|
| `'python' n'est pas reconnu` | Python n'est pas dans le PATH. Réinstalle-le en cochant **« Add python.exe to PATH »** |
| `CONSTRUIRE.bat` se ferme aussitôt | Ouvre-le depuis une invite de commandes pour lire l'erreur, ou regarde `.build\construction.log` |
| L'exe se construit mais se ferme | Lance-le depuis une invite de commandes : le message d'erreur restera affiché |
| **Le port 8772 est déjà utilisé** | Une autre copie tourne déjà. Ferme-la, ou change de port : `set BG_PORT=8773` |
| Page blanche, ou 404 | Tu as lancé `serveur.py` tout seul. Lance `lanceur.py`, ou `BillyGold.exe` |
| Tableau de bord vide | Normal : le robot n'a pas encore tourné. Suis les 4 étapes affichées |
| L'iPhone ne joint pas le PC | `BG_RESEAU=1` oublié, pare-feu Windows, ou les deux ne sont pas sur le même Wi-Fi |
| MT5 : « ce n'est pas un compte démo » | C'est voulu. Mets `COMPTE_REEL = True` **seulement** si tu sais ce que tu fais |
| MT5 : rien ne part | `MODE` est sur `"dry"`, et « Autoriser le trading automatique » doit être coché dans MT5 |
| **L'exe disparaît après sa construction** | L'antivirus l'a supprimé : faux positif classique de PyInstaller, vu pendant nos essais. Utilise **`LANCER.bat`**, qui ne crée aucun exe |
| L'antivirus bloque l'exe | Même chose. C'est **ton** exe, construit sur **ta** machine, à partir du code que tu peux lire. `LANCER.bat` évite le problème |

Toujours bloqué ? Ouvre une issue avec le **message d'erreur complet**, ta
version de Python et ton système. Jamais d'identifiant ni de mot de passe dans
une issue : elle est publique.
