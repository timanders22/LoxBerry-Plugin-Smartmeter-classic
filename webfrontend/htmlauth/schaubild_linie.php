<?php
/** Schaubild der Linie: was gezeigt und bedient wird. Zeichnen, Pruefen und Senden macht schaubild.php. */
if (!function_exists('sm_cfg_read')) { require_once __DIR__ . '/sm_lib.php'; }
if (PHP_SAPI !== 'cli' && realpath((string) $_SERVER['SCRIPT_FILENAME']) === realpath(__FILE__)) { http_response_code(403); exit; }

if (!function_exists('sm_schaubild')) {

/** Die Stunden ab $ab aus dem Ende der Historie: array(stunde => array(bezug, einspeisung)), dazu die Stunden ohne belegte Einheit. */
function sm_schaubild_stunden($ab)
{
    $datei = sm_paths()['datadir'] . '/historie.csv';
    $aus = array();
    $offen = 0;
    $fh = is_readable($datei) ? @fopen($datei, 'rb') : false;
    if ($fh === false) { return array($aus, $offen); }
    $gross = (int) @filesize($datei);
    if ($gross > 262144) { fseek($fh, $gross - 262144); fgets($fh); }
    while (($z = fgets($fh)) !== false) {
        $f = explode(';', trim($z));
        if (count($f) < 7 || preg_match('/^[0-9]+\z/', $f[0]) !== 1 || (int) $f[0] < $ab) { continue; }
        if ($f[4] !== 'Wh') { $offen++; continue; }
        $st = (int) $f[0];
        if (!isset($aus[$st])) { $aus[$st] = array(0.0, 0.0); }
        $aus[$st][0] += (float) $f[2];
        $aus[$st][1] += (float) $f[3];
    }
    fclose($fh);
    ksort($aus);
    return array($aus, $offen);
}

/** Mittlere Leistung in der ruhigsten Stunde der Nacht (0 bis 6 Uhr), mittlerer Wert der letzten Naechte; null unter drei Naechten. */
function sm_schaubild_grundlast(array $stunden, $heute)
{
    $nacht = array();
    foreach ($stunden as $st => $w) {
        if ($st >= $heute || (int) date('G', $st) >= 6) { continue; }
        $t = date('Ymd', $st);
        $nacht[$t] = isset($nacht[$t]) ? min($nacht[$t], $w[0]) : $w[0];
    }
    if (count($nacht) < 3) { return null; }
    sort($nacht);
    return (int) round($nacht[(int) floor(count($nacht) / 2)]);
}

function sm_schaubild()
{
    $L = sm_schaubild_linie();
    $p = sm_paths();
    $cfg = sm_cfg_read();
    $jetzt = time();
    $heute = strtotime('today', $jetzt);
    $morgen = strtotime('tomorrow', $jetzt);
    list($stunden, $offen) = sm_schaubild_stunden(strtotime('-7 days', $heute));
    $merker = json_decode((string) @file_get_contents($p['datadir'] . '/historie_merker.json'), true);
    $stand = null;
    foreach (is_array($merker) && isset($merker['stand']) && is_array($merker['stand']) ? $merker['stand'] : array() as $s) {
        if (isset($s['ts'])) { $stand = max((int) $stand, (int) $s['ts']); }
    }
    $laufend = null;
    $stunde = $jetzt - $jetzt % 3600;
    foreach (is_array($merker) && isset($merker['offen']) && is_array($merker['offen']) ? $merker['offen'] : array() as $o) {
        if (isset($o['stunde'], $o['bezug'], $o['einheit']) && (int) $o['stunde'] === $stunde && $o['einheit'] === 'Wh') { $laufend += (float) $o['bezug']; }
    }
    $kosten = sm_kosten_stand();
    $preise = isset($kosten['preise_tag']['datum'], $kosten['preise_tag']['ct']) && $kosten['preise_tag']['datum'] === date('Y-m-d', $jetzt) && is_array($kosten['preise_tag']['ct'])
        ? array_filter($kosten['preise_tag']['ct'], 'is_numeric') : array();
    $mittel = $preise ? array_sum($preise) / count($preise) : null;
    $grund = sm_schaubild_grundlast($stunden, $heute);

    $last = array();
    $geld = array();
    $groesste = 0;
    $da = false;
    $summe = 0.0;
    for ($st = $heute; $st < $morgen; $st += 3600) {
        $h = date('G', $st);
        $ist = $st === $stunde;
        $wh = isset($stunden[$st]) ? $stunden[$st][0] : ($ist ? $laufend : null);
        $ct = isset($preise[$h]) ? (float) $preise[$h] : null;
        $k = $wh !== null && $ct !== null ? round($wh / 1000 * $ct, 2) : null;
        if ($wh !== null) { $da = true; $groesste = max($groesste, $wh); }
        if ($k !== null) { $summe += $k; }
        $spanne = sprintf(sm_t('BILD.SPANNE'), $h, date('G', $st + 3600)) . ($ist ? ' ' . sm_t('BILD.LAUFEND') : '');
        $last[] = array('name' => $h, 'text' => $spanne . ($k !== null ? ', ' . schaubild_mit($k, array('einheit' => 'ct', 'stellen' => 1), $L) : ''), 'wert' => $wh === null ? null : (int) round($wh), 'art' => '', 'jetzt' => $ist);
        $geld[] = array('name' => $h, 'text' => $spanne . ($ct !== null ? ', ' . schaubild_mit($ct, array('einheit' => 'ct/kWh', 'stellen' => 1), $L) : ''), 'wert' => $k, 'art' => $ct !== null && $ct > $mittel ? 'warn' : 'gut', 'jetzt' => $ist);
    }
    $regler = array();
    $linien = array();
    if ($da && $grund) {
        $regler[] = array('id' => 'grundlast', 'name' => sm_t('BILD.R_GRUND'), 'art' => 'ganz', 'min' => 0, 'max' => max(1000, 100 * (int) ceil(max($groesste, 2 * $grund) / 100)), 'schritt' => 10, 'einheit' => 'Wh', 'wert' => $grund, 'hilfe' => sm_t('BILD.H_GRUND'));
        $linien[] = array('name' => sm_t('BILD.GRUND'), 'wert' => $grund, 'art' => 'plan', 'regler' => 'grundlast', 'zaehlen' => 'unter');
    }
    $kosten_an = sm_cfg_get($cfg, 'KOSTEN', 'AKTIV', '0') === '1';
    $teile = array(
        array('art' => 'balken', 'id' => 'last', 'titel' => sm_t('BILD.T_LAST'), 'text' => $linien ? sm_t('BILD.X_LAST') : '', 'einheit' => 'Wh', 'min' => 0, 'balken' => $da ? $last : array(), 'linien' => $linien, 'leer' => sm_t($offen ? 'BILD.LEER_EINHEIT' : 'BILD.LEER')),
        array('art' => 'balken', 'id' => 'kosten', 'titel' => sm_t('BILD.T_KOSTEN'), 'text' => $da && $preise ? sprintf(sm_t('BILD.X_KOSTEN'), schaubild_zahl($summe / 100, 2, $L), schaubild_zahl($mittel, 1, $L)) : '', 'einheit' => 'ct', 'stellen' => 1, 'min' => 0,
            'balken' => $da && $preise ? $geld : array(), 'legende' => array('gut' => sm_t('BILD.BILLIG'), 'warn' => sm_t('BILD.TEUER')), 'leer' => sm_t(!$da ? 'BILD.LEER' : ($kosten_an ? 'BILD.LEER_PREISE' : 'BILD.LEER_KOSTEN'))));

    $bezug = array();
    $ein = array();
    $speist = false;
    foreach ($stunden as $st => $w) {
        $bezug[] = array($st, (int) round($w[0]));
        $ein[] = array($st, (int) round($w[1]));
        $speist = $speist || $w[1] > 0;
    }
    $reihen = array(array('name' => sm_t('BILD.BEZUG'), 'punkte' => $bezug));
    if ($speist) { $reihen[] = array('name' => sm_t('BILD.EINSPEISUNG'), 'punkte' => $ein); }
    $teile[] = array('art' => 'verlauf', 'id' => 'woche', 'titel' => sm_t('BILD.T_WOCHE'), 'einheit' => 'Wh', 'min' => 0, 'luecke' => 5400, 'reihen' => $reihen, 'leer' => sm_t($offen ? 'BILD.LEER_EINHEIT' : 'BILD.LEER'));

    $tage = array();
    foreach (array_reverse(sm_kosten_tage(14)) as $t) {
        $eur = is_numeric($t['eur']) && (float) $t['eur'] >= 0 ? (float) $t['eur'] : null;
        $ts = strtotime($t['datum']);
        $tage[] = array('name' => date('j.', $ts), 'text' => date('d.m.Y', $ts) . ($eur !== null ? ', ' . sprintf(sm_t('BILD.TAG'), schaubild_mit((float) $t['kwh'], array('einheit' => 'kWh', 'stellen' => 1), $L), (int) $t['stunden']) : ''), 'wert' => $eur);
    }
    if ($tage) { $teile[] = array('art' => 'balken', 'id' => 'tage', 'titel' => sm_t('BILD.T_TAGE'), 'einheit' => '€', 'stellen' => 2, 'min' => 0, 'balken' => $tage); }

    $vz = sm_vz_read();
    $grenze = function_exists('smg_alter_grenze') ? smg_alter_grenze(sm_cfg_get($cfg, 'MAIN', 'CRON', '5'), !empty($vz['enabled'])) : 0;
    $hinweis = $offen && $da ? sprintf(sm_t('BILD.M_OFFEN'), $offen) : '';
    return array('stand' => $stand, 'alt_ab' => $grenze > 0 ? max(300, $grenze) : PHP_INT_MAX, 'hinweis' => $hinweis, 'teile' => $teile, 'regler' => $regler);
}

function sm_schaubild_linie()
{
    return array(
        't' => 'sm_t',
        'titel' => sm_t('ALLG.TITEL'),
        'bild' => 'sm_schaubild',
        'cfg' => function () { $c = sm_legacy_read(); return array('schaubild' => array('takt' => $c['schaubild_takt'], 'steuern' => $c['schaubild_steuern'])); },
        'speichern' => function ($block) { return sm_cfg_set('MAIN', array('schaubild_takt' => (string) $block['takt'], 'schaubild_steuern' => (string) $block['steuern'])) ? true : sprintf(sm_t('FEHLER.SCHREIBEN'), 'smartmeter.cfg'); },
    );
}

}
return sm_schaubild_linie();
