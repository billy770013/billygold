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

Deux programmes gratuits, à installer une seule fois :

| | Où le trouver | Attention |
|---|---|---|
| **Python** | [python.org/downloads](https://www.python.org/downloads/) | Coche **« Add python.exe to PATH »** |
| **MetaTrader 5** | [metatrader5.com](https://www.metatrader5.com/fr/download) | Rien de spécial : Suivant, Suivant, Terminer |

> [!IMPORTANT]
> Pendant l'installation de Python, coche **« Add python.exe to PATH »**, en
> bas de la première fenêtre. C'est la case que tout le monde oublie, et sans
> elle rien ne marchera.

### Lancer BillyGold

**1.** Ouvre le dossier `version-pc`.

**2.** Double-clique **`LANCER.bat`**.

Une fenêtre noire s'ouvre et installe ce qu'il manque (la première fois
seulement, une minute environ). Puis ton navigateur s'ouvre tout seul.

**3.** La page te demande ton compte **MetaTrader 5** : trois cases, comme dans
l'app iPhone.

<p align="center"><img src="docs/images/premier-lancement.png" width="640" alt="L'écran de premier lancement : numéro de compte, mot de passe, serveur"></p>

| Case | Ce que tu mets |
|---|---|
| Numéro de compte (Login) | Le numéro que MetaTrader t'a donné, que des chiffres |
| Mot de passe principal | Le mot de passe **principal**, pas celui « investisseur » |
| Serveur | Déjà rempli : `MetaQuotes-Demo`. Change-le seulement si ton courtier t'en a donné un autre |

Tu n'as pas encore de compte ? Clique sur **« Je n'ai pas encore de compte
démo »** dans la page : les six étapes sont écrites, avec les noms exacts des
menus. C'est gratuit, et l'argent est fictif.

**4.** Clique **Connecter mon compte**. MetaTrader 5 s'ouvre tout seul : laisse-le
ouvert. Au bout de quelques secondes, le tableau de bord apparaît. Le robot
tourne.

C'est tout. **Aucun fichier à ouvrir, aucune commande à taper.** Ton mot de
passe reste sur ton PC, dans `version-pc/donnees/`, et ce dossier n'est jamais
envoyé sur GitHub.

**Pour arrêter :** ferme la fenêtre noire. Le robot s'arrête avec elle, même
si le navigateur reste ouvert. Tes positions ouvertes gardent leur stop et
leur objectif, posés chez le courtier.

**Le lendemain :** double-clique de nouveau `LANCER.bat`. Ton compte est
retenu, le robot repart directement.

**Changer de compte :** bouton **« Changer de compte MT5 »**, dans la carte
Commandes.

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

### Pour aller plus loin : tester la stratégie toi-même

Pas obligatoire pour faire tourner le robot. Mais si tu veux savoir ce que
vaut la stratégie avant de lui confier un compte, voilà l'ordre :

```
1.  récupérer l'historique   python robot/recup_rapide.py
2.  tester sur le passé      python robot/backtest.py
3.  suivre en direct         python robot/papier.py      (argent fictif)
```

À taper dans le dossier `version-pc`, dans une invite de commandes.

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
est la plus directe : le robot, MetaTrader et le tableau de bord sont sur la
même machine.

Le branchement se fait **dans la page**, au premier lancement (voir plus
haut). Deux choses à vérifier dans MetaTrader 5 :

1. **Le trading algorithmique est autorisé.** *Outils → Options → Expert
   Advisors* → coche **« Autoriser le trading algorithmique »**. Le bouton
   **Algo Trading**, en haut de la fenêtre, doit être vert. Si le robot voit
   qu'il est coupé, le tableau de bord te le dit en rouge.
2. **Le symbole de l'or existe** chez ton courtier, sous le nom `XAUUSD`. C'est
   le cas chez MetaQuotes (le compte démo par défaut).

### Démo d'abord, toujours

Le robot **refuse un compte réel** par défaut : il s'arrête, et la page
t'explique pourquoi.

> [!CAUTION]
> **Le compte réel.** C'est ton choix, et il est possible : coche **« C'est un
> compte réel »** dans le formulaire, puis confirme que tu acceptes le risque.
> Le robot démarre alors avec des plafonds : **20 € de perte maximum par
> trade, 50 € par jour, 0,1 lot, 5 % du compte**. Tu peux les changer dans la
> carte « Plafonds ». N'engage qu'une somme que tu peux perdre en entier sans
> que ça change ta vie. Laisse d'abord tourner le robot **plusieurs semaines en
> démo**.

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
| La page reste sur « Le robot se connecte… » | MetaTrader 5 n'est pas installé, ou une fenêtre de mise à jour l'attend. Ouvre-le une fois toi-même |
| « MetaTrader refuse ton numéro ou ton mot de passe » | Mot de passe **investisseur** au lieu du principal, faute de frappe, ou compte démo expiré (30 jours sans connexion chez MetaQuotes) : crées-en un nouveau |
| « MetaTrader 5 ne s'ouvre pas » | Installe-le depuis metatrader5.com, ouvre-le une fois, puis clique de nouveau sur Connecter |
| « Il manque un morceau à Python » | Le paquet MetaTrader5 ne s'est pas installé. Relance `LANCER.bat` avec Internet. Il faut Python **64 bits** (celui de python.org l'est par défaut) |
| « Ce compte est un compte RÉEL » | C'est voulu. Utilise un compte démo, ou coche « compte réel » si tu sais ce que tu fais |
| « MetaTrader n'autorise pas le robot à trader » | Clique sur **Algo Trading** en haut de MetaTrader 5 : il doit devenir vert |
| L'iPhone ne joint pas le PC | `LANCER-POUR-IPHONE.bat` pas utilisé, pare-feu Windows, ou les deux ne sont pas sur le même Wi-Fi |
| **L'exe disparaît après sa construction** | L'antivirus l'a supprimé : faux positif classique de PyInstaller, vu pendant nos essais. Utilise **`LANCER.bat`**, qui ne crée aucun exe |
| L'antivirus bloque l'exe | Même chose. C'est **ton** exe, construit sur **ta** machine, à partir du code que tu peux lire. `LANCER.bat` évite le problème |

Toujours bloqué ? Ouvre une issue avec le **message d'erreur complet**, ta
version de Python et ton système. Jamais d'identifiant ni de mot de passe dans
une issue : elle est publique.
