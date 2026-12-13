<?php
/**
 * Cronjob pro Kanal:  php /pfad/zu/app/cron.php prod   (bzw. q, t)
 * Ruft die Automationen der Version auf, die dem Kanal gerade zugewiesen ist
 * (ab Weiche 1.3.2 im globalen Bereich eingebunden, siehe index.php).
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require __DIR__ . '/weiche/Weiche.php';
require Weiche::cliFile((string)($argv[1] ?? 'prod'));
