#!/usr/bin/env python3
"""BillyGold — lanceur de la version PC.

Démarre le serveur BillyGold sur ta machine, qui lance lui-même le robot, puis
ouvre le tableau de bord dans ton navigateur. Au premier lancement, la page te
demande ton compte MetaTrader 5 : tu n'as aucun fichier à modifier.

C'est ce fichier que lancent LANCER.bat et LANCER-POUR-IPHONE.bat, et que
CONSTRUIRE.bat transforme en BillyGold.exe. À la main :

    python lanceur.py

Rien ne sort de ta machine : le serveur écoute sur 127.0.0.1, c'est-à-dire
toi et personne d'autre (sauf si tu lances LANCER-POUR-IPHONE.bat).
"""
import json
import os
import runpy
import shutil
import socket
import sys
import threading
import time
import webbrowser

FIGE = getattr(sys, "frozen", False)          # True quand on tourne en BillyGold.exe
ICI = os.path.dirname(os.path.abspath(sys.executable if FIGE else __file__))
ROBOT = os.path.join(ICI, "robot")
DONNEES = os.path.join(ICI, "donnees")
CONFIG = os.path.join(ICI, "config")
PORT = os.environ.setdefault("BG_PORT", "8772")


def preparer_donnees():
    """Le dossier donnees/ tient tout ce qui t'est propre : ton compte, tes
    réglages, l'état du robot. Il n'est jamais envoyé sur GitHub."""
    os.makedirs(os.path.join(DONNEES, "bougies"), exist_ok=True)
    # Premier lancement : on part des réglages fournis avec le projet.
    for nom in ("reglages.json", "annonces.json"):
        cible = os.path.join(DONNEES, nom)
        source = os.path.join(CONFIG, nom)
        if not os.path.exists(cible) and os.path.exists(source):
            shutil.copy2(source, cible)


def deja_lance():
    with socket.socket() as s:
        s.settimeout(0.3)
        return s.connect_ex(("127.0.0.1", int(PORT))) == 0


def ouvrir_le_navigateur():
    """Ouvre la page quand le serveur répond vraiment, pas après un délai
    fixe : sur un PC lent, le navigateur afficherait une erreur."""
    for _ in range(80):
        if deja_lance():
            webbrowser.open(f"http://127.0.0.1:{PORT}/")
            return
        time.sleep(0.25)
    print(f"Le serveur ne répond pas. Ouvre http://127.0.0.1:{PORT}/ à la main.")


def lancer_robot():
    """Appelé par le serveur, dans un processus à part : c'est le robot."""
    sys.path.insert(0, ROBOT)
    os.chdir(ROBOT)
    sys.argv = [os.path.join(ROBOT, "robot_pc.py")]
    runpy.run_path(sys.argv[0], run_name="__main__")


def main():
    if not os.path.isdir(ROBOT):
        print("Dossier 'robot' introuvable à côté de ce fichier.")
        print(f"Cherché ici : {ROBOT}")
        print("Lance BillyGold depuis le dossier version-pc, sans rien déplacer.")
        input("Appuie sur Entrée pour fermer.")
        return 1

    if deja_lance():
        print("BillyGold tourne déjà : j'ouvre simplement le tableau de bord.")
        webbrowser.open(f"http://127.0.0.1:{PORT}/")
        return 0

    preparer_donnees()

    os.environ["BG_PC"] = "1"
    os.environ["BG_DONNEES"] = DONNEES
    # Comment relancer le robot : l'exe se relance lui-même avec --robot,
    # sinon Python relance ce fichier.
    cmd = [sys.executable, "--robot"] if FIGE else [sys.executable, os.path.abspath(__file__), "--robot"]
    os.environ["BG_ROBOT_CMD"] = json.dumps(cmd)

    sys.path.insert(0, ROBOT)
    os.chdir(ROBOT)

    print(f"BillyGold démarre sur http://127.0.0.1:{PORT}")
    if os.environ.get("BG_RESEAU") == "1":
        print("Mode réseau local : l'app iPhone pourra joindre ce PC.")
    print("Le tableau de bord s'ouvre dans ton navigateur.")
    print("Ferme cette fenêtre pour tout arrêter (le robot s'arrête avec).")
    print()
    threading.Thread(target=ouvrir_le_navigateur, daemon=True).start()

    try:
        runpy.run_path(os.path.join(ROBOT, "serveur.py"), run_name="__main__")
    except KeyboardInterrupt:
        print("\nArrêté.")
    return 0


if __name__ == "__main__":
    if "--robot" in sys.argv[1:]:
        lancer_robot()
    else:
        sys.exit(main())
