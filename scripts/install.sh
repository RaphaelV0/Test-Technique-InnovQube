#!/bin/bash

echo "Recherche du fichier wp-config.php..."
until [ -f /var/www/html/wp-config.php ]; do
    echo "Le fichier n'existe pas encore (le conteneur WP démarre), attente..."
    sleep 5
done
echo "wp-config.php trouvé !"

if ! wp core is-installed; then
    echo "Installation de WordPress..."
    wp core install \
        --url="$WP_URL" --title="$WP_TITLE" --admin_user="$WP_ADMIN_USER" --admin_password="$WP_ADMIN_PASSWORD" --admin_email="$WP_ADMIN_EMAIL"
    
    echo "Installation du thème Astra..."
    wp theme install astra --activate

    echo "Installation des plugins..."
    wp plugin install wordpress-seo --activate
    wp plugin install redis-cache --activate

    wp redis enable

    echo "Création de la page de test..."
    wp post create --post_type=page --post_title="Page Test Docker" --post_content="Ceci est une page générée par WP-CLI lors du déploiement Docker." --post_status=publish

    echo "Déploiement terminé avec succès !"
else
    echo "WordPress est déjà installé."
fi