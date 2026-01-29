# Rapport de Déploiement : Infrastructure WordPress Dockerisée

**Projet :** Déploiement automatisé d'une stack WordPress/MySQL avec Docker Compose et WP-CLI.  
**Date :** 29 Janvier 2026  
**Auteur : Verchain Raphaël**

---

## 1. Introduction

Ce document détaille la mise en place d'une infrastructure conteneurisée pour héberger un site WordPress. L'objectif était de créer un environnement reproductible, persistant et performant, incluant une base de données MySQL, un cache Redis, une interface d'administration PhpMyAdmin, et une automatisation complète de l'installation via un script WP-CLI.

## 2. Étapes de déploiement

Pour déployer cette solution sur une nouvelle machine, la procédure est la suivante depuis un repo github :

1.  **Préparation :** Cloner le projet et s'assurer que Docker et Docker Compose sont installés.
2.  **Configuration :** Vérifier la présence du fichier `.env` à la racine contenant les identifiants et paramètres du site.
3.  **Lancement des services :**
    ```bash
    docker compose up -d
    ```
4.  **Exécution de l'automatisation :**
    Une fois les conteneurs lancés, le script d'installation est déclenché manuellement via le conteneur WP-CLI :
    ```bash
    docker compose exec wpcli sh /scripts/install.sh
    ```
5.  **Accès :**
    * **Site WordPress :** http://localhost:8080
    * **PhpMyAdmin :** http://localhost:8081

## 3. Choix Techniques

### Architecture Micro-services
L'architecture repose sur 5 services distincts orchestrés par un fichier `docker-compose.yml` unique :

* **Serveur Web (`wordpress`) :** Image officielle `wordpress:latest` (Apache/PHP). Elle gère le trafic HTTP sur le port 8080.
* **Base de données (`db`) :** Image `mysql:latest`. Choisie pour sa robustesse.
* **Automatisation (`wpcli`) :** Image `wordpress:cli`. Ce conteneur éphémère permet d'interagir avec le cœur de WordPress en ligne de commande sans polluer le conteneur serveur web.
* **Cache (`redis`) :** Image `redis:alpine` (version légère). Utilisée pour stocker le cache objet de WordPress et réduire la charge sur la base de données.
* **Administration DB (`phpmyadmin`) :** Ajouté pour faciliter la vérification visuelle des données.

### Gestion des Données (Volumes)
La persistance est assurée par deux volumes nommés :

* **`db_data` :** Monté sur `/var/lib/mysql`. Garantit que la base de données n'est pas perdue lors du redémarrage des conteneurs.
* **`wp_data` :** Monté sur `/var/www/html`. Ce volume est partagé entre le conteneur `wordpress` et le conteneur `wpcli` (qui modifie les fichiers). Cela permet au script WP-CLI d'agir directement sur l'installation active.

### Sécurité et Configuration (`.env`)
Aucun mot de passe n'est écrit en dur dans le code. Toutes les données sensibles (Mots de passe DB, User Admin WP) sont externalisées dans un fichier `.env`, injectées ensuite comme variables d'environnement dans les conteneurs.

### Réseau
Un réseau bridge dédié `wp-network` a été créé pour isoler les communications entre les conteneurs. Seuls les ports nécessaires (8080 pour le web, 8081 pour phpMyAdmin) sont exposés à l'hôte.

## 4. Automatisation via WP-CLI

L'installation manuelle de WordPress étant source d'erreurs et chronophage, un script Bash (`scripts/install.sh`) a été mis en place.

**Logique du script :**

1.  **Attente active ("Wait-for-it") :** Le script vérifie la présence du fichier `wp-config.php` (généré automatiquement par le conteneur WordPress au démarrage) avant de tenter toute action. Cela évite les plantages si la base de données n'est pas encore prête.
2.  **Installation conditionnelle :** Utilisation de `wp core is-installed` pour rendre le script idempotent (il peut être relancé sans écraser une installation existante).
3.  **Configuration automatisée :**
    * Installation du Core (`wp core install`).
    * Mise en place du thème Astra.
    * Installation et activation des plugins (Yoast SEO, Redis Cache).
    * Liaison avec le serveur Redis (`wp redis enable`).
    * Création d'une page de test pour valider le fonctionnement.

## 5. Difficultés rencontrées et Solutions

Durant le développement, plusieurs défis techniques ont été résolus :

### A. Compatibilité MySQL 8 (`caching_sha2_password`)
* **Problème :** Par défaut, MySQL 8 utilise une méthode d'authentification récente non supportée nativement par le client PHP de WordPress, provoquant une erreur *"Database connection error"*.
* **Solution :** Ajout de la directive suivante dans le service `db` pour forcer l'ancienne méthode d'authentification :
    ```yaml
    command: --default-authentication-plugin=mysql_native_password
    ```

### B. Condition de course ("Race Condition")
* **Problème :** Le conteneur `wpcli` démarrait plus vite que le conteneur `wordpress`. WP-CLI tentait de se connecter à la base de données alors que le fichier `wp-config.php` n'avait pas encore été créé par le conteneur WordPress.
* **Solution :** Implémentation d'une boucle d'attente dans le script bash :
    ```bash
    until [ -f /var/www/html/wp-config.php ]; do sleep 5; done
    ```

### C. Permissions Fichiers
* **Problème :** WP-CLI, s'il est exécuté en tant que `root`, crée des fichiers que le serveur web (Apache, utilisateur `www-data`) ne peut pas toujours modifier.
* **Solution :** Configuration de l'utilisateur dans le `docker-compose.yml` pour le service `wpcli` avec `user: "33:33"` (ID de www-data), assurant que tous les fichiers appartiennent au bon utilisateur.

### D. Variables d'environnement
* **Problème :** Les variables définies dans `.env` n'étaient pas accessibles à l'intérieur du script bash.
* **Solution :** Déclaration explicite des variables (`WP_URL`, `WP_TITLE`, etc.) dans la section `environment` du service `wpcli`.

## 6. Améliorations Possibles

Pour passer ce projet en production, les axes d'amélioration suivants sont identifiés :

* **HTTPS / Reverse Proxy :** Ajouter un conteneur Nginx ou Traefik en frontal pour gérer les certificats SSL (Let's Encrypt).
* **Healthchecks Docker :** Remplacer la boucle `sleep` du script par des `healthcheck` natifs dans le `docker-compose.yml` pour contrôler l'ordre de démarrage plus proprement.
* **Sauvegardes :** Ajouter un script ou un conteneur pour dumper la base de données MySQL périodiquement vers un stockage externe.