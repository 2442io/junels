<?php
/**
 * Weiche: entscheidet pro Anfrage, welche Version läuft (siehe weiche/README.md).
 * Diese Datei ändert sich praktisch nie. Versionen liegen in versions/, Zuordnung in data/channels.json.
 *
 * Ab Weiche 1.3.2 wird die Version hier im GLOBALEN Bereich eingebunden (nicht in einer Methode),
 * damit globale Variablen der App (z. B. Übersetzungen in snaff) wirklich global sind.
 */
require __DIR__ . '/weiche/Weiche.php';
if (($__weicheFile = Weiche::route()) !== null) {
    try {
        require $__weicheFile;
    } catch (Throwable $__weicheError) {
        Weiche::crash($__weicheError);
    }
}
