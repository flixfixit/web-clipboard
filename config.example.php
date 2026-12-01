<?php

return [
    // Usually written by the setup (just open the app without a config.php).
    // Hash of the password: php -r "echo password_hash('your-password', PASSWORD_DEFAULT);"
    // If set, it wins over 'pin'.
    'pin_hash' => '',

    // Alternative: plain PIN here or via the CLIPBOARD_PIN environment variable.
    // The placeholder below is rejected: login stays locked until it is changed.
    'pin' => getenv('CLIPBOARD_PIN') ?: 'replace-with-a-long-random-pin',

    // Runtime storage. Keep these files out of git and, if possible, outside
    // the public web root. The defaults work for small shared-hosting setups.
    'data_file' => __DIR__ . '/data.json',
    'files_file' => __DIR__ . '/files.json',
    'upload_dir' => __DIR__ . '/uploads',

    'max_entries' => 50,
    'file_ttl_days' => 7,
    'confirm_delete' => false,
    // Use a unique name per instance when several run on the same domain.
    'session_name' => 'clipboard_session',

    // Login throttling per client IP.
    'login_max_attempts' => 5,
    'login_lockout_minutes' => 15,

    // Bulletin board "Erkenntnisse": file (empty = insights.json next to data_file)
    // and lifecycle in days since posting: hot news, then visible, then archive.
    'insights_file' => '',
    'insights_hot_days' => 7,
    'insights_visible_days' => 37,
    'insights_delete_days' => 60,
];
