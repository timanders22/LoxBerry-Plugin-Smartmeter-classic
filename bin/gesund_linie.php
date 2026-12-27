<?php
/* Angaben fuer den Healthcheck (bin/healthcheck, gesund.php). */
return array(
    'name' => 'Smartmeter Classic',
    'bibliothek' => 'htmlauth/sm_lib.php',
    'lage' => 'sm_gesund_lage',
    'takt' => array('cron.01min', 'cron.05min'),
    'konfig' => array('smartmeter.cfg' => '.backup.smartmeter.cfg', 'vzlogger.json' => '.backup.vzlogger.json',
        'vzlogger.conf' => '.backup.vzlogger.conf'),
);
