#!/usr/bin/env python3
"""BillyGold — lanceur de la version PC.

Démarre le serveur BillyGold sur ta machine, puis ouvre le tableau de bord
dans ton navigateur. C'est ce fichier que `CONSTRUIRE.bat` transforme en
`BillyGold.exe` ; tu peux aussi le lancer directement :

    python lanceur.py

Rien ne sort de ta machine : le serveur écoute sur 127.0.0.1, c'est-à-dire
toi et personne d'autre.
"""
import os
import runpy
import sys
import threading
import time
import webbrowser

ICI = os.path.dirname(os.path.abspath(sys.argv[0]))
PORT = os.environ.setdefault("BG_PORT", "8772")


def ouvrir_le_navigateur():
    """Ouvre la page une fois que le serveur répond.

    On attend vraiment qu'il réponde plutôt que de dormir un temps fixe :
    sur une machine lente, une seconde ne suffit pas, et le navigateur
    afficherait « connexion refusée » alors que tout va bien.
    """
    import socket
    for _ in range(60):
        with socket.socket() as s:
            s.settimeout(0.3)
            if s.connect_ex(("127.0.0.1", int(PORT))) == 0:
                webbrowser.open(f"http://127.0.0.1:{PORT}/")
                return
        time.sleep(0.25)
    print(f"Le serveur n'a pas répondu. Ouvre http://127.0.0.1:{PORT}/ à la main.")


def main():
    robot = os.path.join(ICI, "robot")
    if not os.path.isdir(robot):
        print("Dossier 'robot' introuvable à côté de ce fichier.")
        print(f"Cherché ici : {robot}")
        return 1

    # serveur.py lit ses fichiers de réglages en chemin relatif.
    sys.path.insert(0, robot)
    os.chdir(robot)

    print(f"BillyGold démarre sur http://127.0.0.1:{PORT}")
    if os.environ.get("BG_RESEAU") == "1":
        print("Mode réseau local : l'app iPhone pourra joindre ce PC.")
    else:
        print("Pour que l'app iPhone s'y connecte : BG_RESEAU=1")
    print("Ferme cette fenêtre pour tout arrêter.")
    threading.Thread(target=ouvrir_le_navigateur, daemon=True).start()

    try:
        runpy.run_path(os.path.join(robot, "serveur.py"), run_name="__main__")
    except KeyboardInterrupt:
        print("\nArrêté.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
