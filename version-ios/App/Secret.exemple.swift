import Foundation

// ---------------------------------------------------------------------
//  COPIE CE FICHIER EN  Secret.swift  ET METS TON ADRESSE.
//
//      cp App/Secret.exemple.swift App/Secret.swift
//
//  Secret.swift est dans le .gitignore : il ne partira jamais sur GitHub,
//  et c'est voulu. L'adresse de ton serveur ne regarde que toi.
// ---------------------------------------------------------------------

enum Config {

    /// L'adresse du serveur BillyGold auquel l'app se connecte.
    ///
    /// **Tu n'as pas de serveur en ligne ?** Pas besoin d'en louer un. Lance
    /// la version PC sur ton ordinateur, en autorisant le réseau local :
    ///
    ///     BG_RESEAU=1 python lanceur.py
    ///
    /// Le PC affiche alors son adresse, par exemple `http://192.168.1.42:8772`.
    /// Recopie-la ici. L'iPhone et le PC doivent être sur le même Wi-Fi.
    ///
    /// **Tu as un serveur ?** Mets son adresse, en `https://`.
    ///
    /// Dans les deux cas : pas de barre oblique à la fin.
    static let base = "http://192.168.1.42:8772"

    /// Où l'app va chercher ses mises à jour. Laisse vide si tu n'en
    /// distribues pas : l'app ne cherchera rien et ne dira rien.
    static let majURL = ""
}
