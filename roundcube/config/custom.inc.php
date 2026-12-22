<?php
/**
 * Konfigurasi tambahan Roundcube untuk Mailstack Docker Compose.
 * Terhubung ke container `dovecot` (IMAP) dan `postfix` (SMTP).
 */

$config['imap_conn_options'] = [
    'ssl' => [
        'verify_peer' => false,
        'verify_peer_name' => false,
        'allow_self_signed' => true,
    ],
];

$config['smtp_conn_options'] = [
    'ssl' => [
        'verify_peer' => false,
        'verify_peer_name' => false,
        'allow_self_signed' => true,
    ],
];

// Gunakan kredensial user yang sedang login untuk SMTP submission
$config['smtp_user'] = '%u';
$config['smtp_pass'] = '%p';

// Pengaturan umum yang nyaman dipakai
$config['product_name'] = 'LS Technology Webmail';
$config['language'] = 'id_ID';
$config['enable_spellcheck'] = false;
$config['log_driver'] = 'stdout';
