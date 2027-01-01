# CubeQuantique

Donner une seconde vie au « cube quantique » de R136 Technologies, c'est possible : le transformer en un petit serveur Linux, joignable en SSH par le Wi-Fi.

![Cube en métal doré, gravé de formules mathématiques, posé sur une étagère blanche](docs/images/IMG_4-1024x769.jpg)

*Photo © R136 Technologies, tirée de [son site archivé](https://web.archive.org/web/20190114193350/https://r136.fr/le-produit).*

**Le guide complet est sur la page du projet : <https://flobb.github.io/CubeQuantique/>**

J'ai hérité de ce cube de mon père. Il devait rejoindre un réseau de calcul pour la recherche médicale, mais la société a fermé. À l'intérieur se trouve un mini-ordinateur ordinaire, un **Orange Pi Zero Plus 2 H5** : 4 cœurs ARM 64 bits, 512 Mo de mémoire, Wi-Fi 2,4 GHz et un lecteur de carte microSD.

Une carte Armbian standard ne démarre pas dans le cube. Ce dépôt contient le correctif et le script qui termine l'installation. Le système d'origine n'est pas modifié : sans la carte, le cube redémarre comme avant.

## Installation rapide

Il faut une carte microSD, un PC sous Windows et une **alimentation 5V 2A** (recommandée).

1. [Téléchargez ce dépôt](https://github.com/flobb/CubeQuantique/archive/refs/heads/main.zip) et décompressez-le.
2. Dans [Armbian Imager](https://imager.armbian.com/), créez un profil de premier démarrage avec le Wi-Fi 2,4 GHz, **le pays du Wi-Fi**, un utilisateur avec son mot de passe et **le mot de passe root**.
3. Choisissez la carte **Orange Pi Zero Plus 2 H5**, puis sélectionnez **Debian 13 (Trixie) Minimal**.
4. Lancez l'installation d'Armbian sur la carte SD (son contenu sera effacé).
5. Corrigez la carte depuis le dossier `scripts` :

   ```powershell
   powershell -ExecutionPolicy Bypass -File patch-sdcard.ps1
   ```

6. Mettez la carte dans le cube débranché, branchez-le et attendez 5 à 10 minutes.
7. Cherchez l'adresse de `orangepizeroplus2-h5` dans votre box, puis [autorisez votre clé SSH](https://flobb.github.io/CubeQuantique/#cle-ssh) sur le cube. Elle est obligatoire : les mots de passe seront ensuite refusés à distance.
8. Terminez l'installation :

   ```sh
   scp setup-cube.sh UTILISATEUR@ADRESSE_IP:
   ssh -t UTILISATEUR@ADRESSE_IP "sudo bash setup-cube.sh"
   ssh -t UTILISATEUR@ADRESSE_IP "sudo cube-maintenance end"
   ```

9. Connectez-vous avec `ssh UTILISATEUR@cube.local`.

En cas de problème, voyez le [dépannage](https://flobb.github.io/CubeQuantique/#depannage).

## Un système en lecture seule

Pour ménager la carte SD, le cube n'y écrit rien au quotidien : **tout changement disparaît au redémarrage**. Pour installer un logiciel ou changer un réglage :

1. `sudo cube-maintenance`, puis reconnectez-vous après le redémarrage ;
2. faites vos changements ;
3. `sudo cube-maintenance end`.

Pour rester en écriture, tapez `sudo cube-maintenance writable` à l'étape 2 ; `sudo cube-maintenance readonly` annule ce choix. **C'est déconseillé sans une carte microSD de qualité** (type « Endurance ») : voyez [le guide](https://flobb.github.io/CubeQuantique/#ecriture).

Les mises à jour de sécurité, noyau compris, s'installent la nuit. Si un nouveau noyau ne retrouve pas le réseau, le cube revient au précédent.

## Contenu

| Fichier | Rôle |
|---|---|
| [`patch-sdcard.ps1`](scripts/patch-sdcard.ps1) | Windows : corrige la carte écrite par Armbian Imager |
| [`setup-cube.sh`](scripts/setup-cube.sh) | Sur le cube : nom `cube.local`, sécurité, noyau Debian, lecture seule, mises à jour, voyants |
| [`boot-cube.cmd`](scripts/boot-cube.cmd), `u-boot-cube.bin` | Fichiers de démarrage utilisés par `patch-sdcard.ps1` |
| `u-boot-cube-2023.bin` | Ancien programme de démarrage, à utiliser si le nouveau ne démarre pas |

## Ce qui a été testé

- **Testé sur un seul cube** (1er janvier 2027) : installation complète en une seule fois, U-Boot 2026.10-rc5, noyau Debian 6.12, lecture seule, connexion par clé SSH, pare-feu, `cube.local`, mode maintenance, mode écriture permanent, mise à jour nocturne (lancée à la main) et retour au noyau précédent après un plantage provoqué.
- **Problème non expliqué** : au tout premier démarrage, le cube a une fois accepté le mot de passe SSH sans ouvrir la session. Le débrancher 5 secondes a suffi, et cela ne s'est pas reproduit.
- **Pas encore testé** : fonctionnement sur plusieurs semaines. Gardez une carte de rechange. Si les voyants restent éteints, réécrivez la carte et corrigez-la avec `patch-sdcard.ps1 -OldBootloader`, qui installe l'ancien U-Boot 2023.10.
- La version précédente a été testée sur un seul cube, avec Armbian community 26.11.0-trunk.181 (Debian 13 minimal), depuis Windows 11 avec Armbian Imager 2.5.1.
- La correction de la carte se fait uniquement sous Windows.
- Le programme de démarrage et le micrologiciel du Wi-Fi ne se mettent pas à jour tout seuls : gardez le cube sur votre réseau local.
- Une carte préparée avec une version précédente doit être réinstallée.

Votre cube se comporte autrement ? Ouvrez une [issue](https://github.com/flobb/CubeQuantique/issues) avec le modèle de carte, la version d'Armbian et l'état des voyants.

## Licences

Scripts sous [MIT](LICENSE), textes et dessin sous [CC BY 4.0](LICENSES/CC-BY-4.0.txt). La photo du cube appartient à R136 Technologies et n'est couverte par aucune de ces licences. `u-boot-cube.bin` provient de Debian et `u-boot-cube-2023.bin` d'Armbian. Ils gardent leurs propres licences, détaillées avec leurs sources dans [THIRD-PARTY.md](THIRD-PARTY.md).

Projet indépendant, sans lien avec R136 Technologies, Xunlong (Orange Pi) ni Armbian.
