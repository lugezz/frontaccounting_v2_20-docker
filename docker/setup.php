<?php
/**
 * docker/setup.php
 *
 * First-boot initialisation script that replaces the FA install wizard.
 * It is idempotent: running it a second time does nothing if the schema
 * is already present.
 *
 * What it does (mirrors install/index.php → do_install()):
 *   1. Waits for MySQL to be ready.
 *   2. Imports sql/en_US-new.sql (US GAAP 8-digit chart of accounts).
 *   3. Sets company name and admin credentials.
 *   4. Copies config.default.php → config.php.
 *   5. Writes lang/installed_languages.inc (English + Spanish if files exist).
 *
 * Run by entrypoint.sh automatically when tmp/.setup_done is absent.
 */

// ─── Config from environment ──────────────────────────────────────────────────
$host     = getenv('DB_HOST')           ?: 'db';
$port     = (int)(getenv('DB_PORT')     ?: 3306) ?: 3306;
$user     = getenv('DB_USER')           ?: '';
$pass     = getenv('DB_PASSWORD')       ?: '';
$dbname   = getenv('DB_NAME')           ?: '';
$tbpref   = getenv('DB_PREFIX')         ?: '0_';
$coyname  = getenv('FA_COMPANY_NAME')   ?: 'FrontAccounting';
$adm_user = getenv('FA_ADMIN_USER')     ?: 'admin';
$adm_pass = getenv('FA_ADMIN_PASSWORD') ?: 'admin';

$app_root = '/var/www/html';
$sql_file = "$app_root/sql/en_US-new.sql";

// ─── Connect with retry ───────────────────────────────────────────────────────
$db = null;
for ($attempt = 1; $attempt <= 30; $attempt++) {
    $db = @new mysqli($host, $user, $pass, $dbname, $port);
    if (!$db->connect_error) {
        echo "[setup] Connected to MySQL at $host.\n";
        break;
    }
    echo "[setup] Waiting for DB ({$db->connect_error}) — attempt $attempt/30...\n";
    sleep(2);
    $db = null;
}
if ($db === null) {
    die("[setup] FATAL: Could not connect to database after 30 attempts.\n");
}

$db->set_charset('utf8mb4');
$db->query("SET sql_mode=''");
$db->query("SET foreign_key_checks=0");

// ─── Check if schema is already present ───────────────────────────────────────
$r = $db->query("SHOW TABLES LIKE '{$tbpref}users'");
if ($r && $r->num_rows > 0) {
    echo "[setup] Schema already present — skipping SQL import.\n";
} else {
    // ─── Import SQL schema ────────────────────────────────────────────────────
    echo "[setup] Importing FA schema ($sql_file)...\n";
    $sql = file_get_contents($sql_file);
    if ($sql === false) {
        die("[setup] FATAL: Cannot read $sql_file\n");
    }

    // Strip charset override — we use utf8mb4 at the connection level
    $sql = preg_replace('/^\s*SET\s+NAMES\s+\w+\s*;/mi', '', $sql);

    // Remove single-line comments BEFORE splitting so that comment lines
    // preceding INSERT statements don't cause those statements to be skipped.
    $sql = preg_replace('/^--[^\n]*\n/m', '', $sql);

    // Split on statement boundaries; FA SQL uses plain ;\n separators
    $statements = array_filter(array_map('trim', explode(";\n", $sql)));

    // Errors that are safe to ignore (already-exists, duplicate key, etc.)
    $ignored = [1022, 1050, 1060, 1061, 1062, 1091];
    $fatal   = 0;

    foreach ($statements as $stmt) {
        if ($stmt === '') continue;
        if (!$db->query($stmt)) {
            if (!in_array($db->errno, $ignored)) {
                echo "[setup] SQL error [{$db->errno}]: {$db->error}\n";
                $fatal++;
            }
        }
    }

    if ($fatal > 0) {
        die("[setup] FATAL: $fatal error(s) during schema import. Aborting.\n");
    }
    echo "[setup] Schema imported successfully (US GAAP chart of accounts).\n";
}

// ─── Update company name (stored in 0_sys_prefs) ────────────────────────────
$e_coy = $db->real_escape_string($coyname);
$db->query("UPDATE {$tbpref}sys_prefs SET value='$e_coy' WHERE name='coy_name'");
echo "[setup] Company name set to '$coyname'.\n";

// ─── Update admin credentials ─────────────────────────────────────────────────
$e_user    = $db->real_escape_string($adm_user);
$pass_hash = md5($adm_pass);
$db->query("UPDATE {$tbpref}users SET password='$pass_hash', user_id='$e_user' WHERE user_id='admin'");
echo "[setup] Admin user set to '$adm_user'.\n";

$db->close();

// ─── config.php ───────────────────────────────────────────────────────────────
$cfg_src = "$app_root/config.default.php";
$cfg_dst = "$app_root/config.php";
if (!file_exists($cfg_dst)) {
    copy($cfg_src, $cfg_dst)
        ? print("[setup] config.php created.\n")
        : print("[setup] WARNING: Could not create config.php.\n");
}

// ─── lang/installed_languages.inc ────────────────────────────────────────────
$lang_dir  = "$app_root/lang";
$lang_file = "$lang_dir/installed_languages.inc";

if (!file_exists($lang_file)) {
    $langs = [
        0 => [
            'code'     => 'C',
            'name'     => 'English',
            'encoding' => 'iso-8859-1',
            'path'     => 'lang/en_US',
        ],
    ];

    // Add Spanish (es_AR) if the language files are present.
    // lang/es_AR ships in the project tree (COPY'd into the image).
    // The .mo is versioned (es_AR-2.4.1-3.mo) so 'version' must be set
    // so FA constructs the correct gettext domain.
    $es_mo = "$app_root/lang/es_AR/LC_MESSAGES/es_AR-2.4.1-3.mo";
    if (file_exists($es_mo)) {
        $langs[1] = [
            'name'     => 'Spanish (Argentina)',
            'package'  => 'es_AR',
            'code'     => 'es_AR',
            'encoding' => 'iso-8859-1',
            'version'  => '2.4.1-3',
            'path'     => 'lang/es_AR',
        ];
        $dflt_lang = 'es_AR';
        echo "[setup] Spanish (es_AR) language enabled and set as default.\n";
    } else {
        echo "[setup] Spanish files not found — install via Setup → Install Language after login.\n";
    }

    $dflt_lang = isset($langs[1]) ? 'es_AR' : 'C';
    $content   = "<?php\n\n";
    $content  .= "\$installed_languages = " . var_export($langs, true) . ";\n\n";
    $content  .= "\$dflt_lang = '$dflt_lang';\n";

    is_writable($lang_dir) && file_put_contents($lang_file, $content) !== false
        ? print("[setup] lang/installed_languages.inc written.\n")
        : print("[setup] WARNING: Could not write lang/installed_languages.inc.\n");
}

// ─── Done ─────────────────────────────────────────────────────────────────────
echo "\n[setup] FrontAccounting is ready.\n";
echo "[setup] Login → user: $adm_user  /  password: $adm_pass\n";
echo "[setup] Change the password at Setup → Users after first login.\n\n";
