#!/bin/sh

# Bash script which is executed in case of an update (if this plugin is already
# installed on the system). This script is executed as very first step (*BEFORE*
# preinstall.sh) and can be used e.g. to save existing configfiles to /tmp 
# during installation. Use with caution and remember, that all systems may be
# different!
#
# Exit code must be 0 if executed successfully.
#
# Will be executed as user "loxberry".
#
# We add 5 arguments when executing the script:
# command <TEMPFOLDER> <NAME> <FOLDER> <VERSION> <BASEFOLDER>
#
# For logging, print to STDOUT. You can use the following tags for showing
# different colorized information during plugin installation:
#
# <OK> This was ok!"
# <INFO> This is just for your information."
# <WARNING> This is a warning!"
# <ERROR> This is an error!"
# <FAIL> This is a fail!"

# To use important variables from command line use the following code:
# [upgrade_daten] Argumente des Installers festhalten - unten sichert der gemeinsame Baustein
# [upgrade_daten] upgrade_daten.sh (neben diesem Skript) den ganzen Datenordner.
UPGD_ORDNER="$3"; UPGD_WURZEL="$5"
[ -f "$(dirname "$0")/upgrade_daten.sh" ] || { echo "<FAIL> Der Baustein upgrade_daten.sh fehlt neben $(basename "$0") - das Paket ist unvollstaendig, nichts angefasst."; exit 2; }
# [upgrade_daten] Einstellungen und Dienstmerker festhalten; nach einem abgebrochenen Update zuerst dessen Stand herstellen.
. "$(dirname "$0")/upgrade_daten.sh" && upgrade_daten_anfang "$UPGD_ORDNER" "$UPGD_WURZEL" "$(dirname "$0")"

ARGV0=$0 # Zero argument is shell command
#echo "<INFO> Command is: $ARGV0"

ARGV1=$1 # First argument is temp folder during install
#echo "<INFO> Temporary folder is: $ARGV1"

ARGV2=$2 # Second argument is Plugin-Name for scipts etc.
#echo "<INFO> (Short) Name is: $ARGV2"

ARGV3=$3 # Third argument is Plugin installation folder
#echo "<INFO> Installation folder is: $ARGV3"

ARGV4=$4 # Forth argument is Plugin version
#echo "<INFO> Installation folder is: $ARGV4"

ARGV5=$5 # Fifth argument is Base folder of LoxBerry
#echo "<INFO> Installation folder is: $ARGV5"

ARGV6=$6 # Sechstes Argument ist der Arbeitsordner des Installers (absolut)

# ===========================================================================
# DIE MARKE "AKTUALISIERUNG LAEUFT" - ALS ERSTES, VOR JEDEM ANDEREN SCHRITT
#
# NEU MIT 2.8.3. Zwischen dem Augenblick, in dem der Installer die
# Cron-Dateien neu anlegt, und dem Augenblick, in dem postinstall.sh die
# Konfiguration zurueckspielt, liegt auf dem Geraet fast eine Minute
# (an der Einspeisebremse 0.9.19 gemessen, Regeln/06).
#
# Was in dieser Luecke dieser Linie wirklich anlaeuft, ist am 18.09.2026 in
# WSL/Ubuntu nachgestellt worden
# (Pruefung-Smartmeter-classic-2.8.3/messe_luecke.vorher.txt):
#
#   L1  cron.01min: fetch_vzlogger.pl steigt aus (vzlogger.json ist weg),
#       sm_historie.php legt data/plugins/<ordner>/historie_merker.json NEU
#       an - den echten holt postupgrade.sh danach zurueck.
#   L2b Die Verknuepfung des klassischen Lesers heisst seit 2.8.2
#       <NAME>-legacy und ueberlebt das Abraeumen; fetch.php laeuft also in
#       der Luecke und legt daten.lock und fetch.log auf der Ramdisk an.
#   L3  daemon/daemon startet in der Luecke NICHTS - ohne vzlogger.json
#       kommt es am Schalter nicht vorbei.
#   L5  Faellt ein Systemstart aber in das Fenster NACH postinstall.sh -
#       vzlogger.json ist dann wieder da -, standen danach ZWEI vzlogger:
#       der aus der Zeit vor dem Update lief weiter (nichts in dieser Linie
#       haelt ihn an). Gemessen: "L5 vzlogger-Prozesse: 2 (erwartet 1)".
#
# Die Marke schliesst genau dieses Fenster. Sie liegt NEBEN dem Datenordner,
# sonst loeschte purge_installation sie mit (plugininstall.pl :1631).
# daemon/daemon, der Waechter in bin/fetch_vzlogger.pl und der Knopf
# "vzlogger neu starten" in der Oberflaeche achten sie, solange sie juenger
# als 3600 s ist; postroot.sh entfernt sie ueber einen trap, uninstall
# raeumt sie weg.
# ===========================================================================
# 05.11.2026: ein Ordnername mit "/" oder "." waere ein Pfad hinaus (dieselbe Formel wie MGiSmart und Govee).
case "$ARGV3" in
    ''|.|..|*/*) echo "<FAIL> Unbrauchbarer Ordnername '$ARGV3' - nichts angefasst."; exit 2 ;;
esac
# 05.11.2026: ohne Wurzel wird nichts gesichert; Rueckgabewert 2, sonst liefe der Purge weiter.
if [ -z "$ARGV5" ] || [ ! -d "$ARGV5/config/plugins" ] || [ ! -d "$ARGV5/data/plugins" ] \
   || [ ! -f "$ARGV5/config/system/general.json" ]; then
    echo "<FAIL> Kein LoxBerry-Wurzelverzeichnis erkannt ('$ARGV5') - nichts gesichert, das Update wird abgebrochen."
    exit 2
fi
if [ -n "$ARGV3" ] && [ -n "$ARGV5" ]; then
	SM_MARKE="$ARGV5/data/plugins/$ARGV3.upgrade_laeuft"
	[ -f "$SM_MARKE" ] && SM_MARKE_VORHER=1
	mkdir -p "$ARGV5/data/plugins" 2>/dev/null
	# Die Umleitung in eine Unterschale: scheitert sie (Datenordner nur
	# lesbar), meldet die SCHALE "cannot create ..." auf die Fehlerausgabe -
	# ein "2>/dev/null" am Befehl selbst faengt das nicht. Gemeldet wird
	# stattdessen die Zeile darunter, die die Wirkung gemessen hat.
	( date +%s > "$SM_MARKE" ) 2>/dev/null
	if [ -s "$SM_MARKE" ]; then
		echo "<OK> Der Start von vzlogger ist bis zum Ende der Installation gesperrt."
	else
		# 05.11.2026: ohne Marke haelt die Installation das Update fuer eine Neuinstallation und legt die Einstellungen beiseite; bis hierher nur eine Warnung.
		rm -f "$SM_MARKE" 2>/dev/null
		echo "<FAIL> Die Marke $SM_MARKE liess sich nicht anlegen - die Aktualisierung wird abgebrochen,"
		echo "<FAIL> die bisherige Fassung bleibt unveraendert installiert."
		exit 2
	fi
fi

# ---------------------------------------------------------------------------
# WARUM ES DIESE SICHERUNG UEBERHAUPT BRAUCHT
#
# BERICHTIGT AM 26.08.2026. Hier stand: "LoxBerry loescht den Konfigordner
# beim Upgrade NICHT - es kopiert aber die mitgelieferten Dateien darueber."
# Der zweite Halbsatz stimmt, der erste nicht.
#
# Nachgemessen an sbin/plugininstall.pl, Zweig master, Commit 666baf1de87a
# vom 21.08.2026 (die Fundstellen stehen in REGELN_2 unter "Was der
# Installateur beim Upgrade wirklich tut"):
#
#     :858    if ($isupgrade) {
#     :886        &purge_installation;      <- IM Upgrade-Zweig
#     :1629/:1631 rm -rf auf config/plugins/<ordner>/ UND data/plugins/<ordner>/,
#                 im Rumpf, ohne Pruefung auf $option eq "all"
#     :916/:920   ERST DANACH wird config/plugins/<ordner>/ neu angelegt und
#                 der Archivinhalt hineinkopiert
#
# Beim Upgrade ueberlebt in config/ und data/ also NICHTS. Fuer diese
# Sicherung aendert das nichts - sie liegt ohnehin ausserhalb -, wohl aber
# fuer alles, was jemand kuenftig IN den Ordner legen wollte.
#
# Es gibt genau ein Rettungsfenster und genau ein Rueckgabefenster:
# preupgrade.sh laeuft vor :886 und ist die letzte Gelegenheit, etwas
# herauszutragen; postinstall.sh laeuft nach dem Kopieren und ist die erste,
# es zurueckzulegen. postupgrade.sh ist dafuer eine Stufe spaeter.
#
# Dieses Plugin liefert config/smartmeter.cfg mit. Ohne diese Sicherung
# waeren nach jedem Upgrade Zaehlerprofile, Takt, Zugriffstoken und
# Lesekopf-Bezeichnungen auf Werkseinstellung zurueck. Die Reihenfolge im
# Installateur: preupgrade -> abraeumen -> Konfig kopieren -> postinstall
# -> postupgrade.
#
# WOHIN GESICHERT WIRD - UND WARUM NICHT NACH /tmp
#
# Bis 2.3.2 stand hier /tmp/$ARGV1_upgrade. Zwei Anmerkungen dazu:
#
#   Die verbreitete Annahme, $1 sei bereits ein absoluter Pfad und es
#   entstuende der Unsinn /tmp//tmp/uploads/xyz_upgrade, trifft NICHT zu.
#   Der Installer ruft dieses Skript so auf:
#       "$script" "$tempfile" "$pname" "$pfolder" "$pversion" "$lbhomedir" "$tempfolder"
#   $1 ist $tempfile - eine Zufallskennung aus zehn Zeichen (&generate(10)).
#   Der absolute Arbeitsordner kommt als SECHSTES Argument. Ein "cp ...
#   $ARGV1/config" waere deshalb kein Fix, sondern ein Fehler: es gibt
#   keinen Ordner mit diesem Namen, das Kopieren schluege fehl und die
#   Konfiguration waere beim naechsten Upgrade weg.
#
#   Berechtigt ist der zweite Teil des Einwands: /tmp ist auf dem LoxBerry
#   fluechtig. Faellt waehrend des Upgrades der Strom aus, ist die Sicherung
#   fort. Der Arbeitsordner des Installers liegt unter data/system/tmp und
#   wird vom Installer selbst wieder aufgeraeumt - erst NACH postupgrade
#   (plugininstall.pl: "Cleaning" steht hinter dem postupgrade-Aufruf).
#   Genau dorthin wird jetzt gesichert, mit Rueckfall auf den alten Weg,
#   falls eine aeltere LoxBerry-Fassung das sechste Argument nicht liefert.
#
# NICHT MEHR GESICHERT WERDEN DIE PROTOKOLLE. log/plugins liegt auf dem
# LoxBerry fest auf der Ramdisk (sbin/createtmpfsfoldersinit.sh bindet den
# Ordner dorthin) und ist nach jedem Neustart ohnehin leer. Eine Sicherung
# haette nur fluechtige Daten von der Ramdisk in die Ramdisk kopiert.
# ---------------------------------------------------------------------------

if [ -n "$ARGV6" ] && [ -d "$ARGV6" ]; then
	SICHERUNG="$ARGV6/smartmeter_upgrade"
else
	echo "<INFO> Kein Arbeitsordner uebergeben - Rueckfall auf /tmp"
	SICHERUNG="/tmp/${ARGV1}_upgrade"
fi
# Hier stand bis 2.3.14 ein Merker .upgrade_pfad IM Konfigurationsordner,
# den postupgrade.sh lesen sollte. Er kann dort nie ankommen:
# purge_installation entfernt genau dieses Verzeichnis, bevor postupgrade
# laeuft (siehe oben). Der Merker war also eine falsche Faehrte - beide
# Skripte rechnen den Pfad ohnehin aus DEMSELBEN Argument aus, und das ist
# die eine Stelle, an der sie nicht auseinanderlaufen koennen.

echo "<INFO> Sicherungsordner: $SICHERUNG"
mkdir -p "$SICHERUNG/config"

# ===========================================================================
# DIE VERBRAUCHSHISTORIE
#
# data/plugins/<ordner>/ wird bei JEDEM Upgrade abgeraeumt - purge_installation
# in plugininstall.pl macht das, und zwar bevor postupgrade.sh laeuft. Eine
# Historie ueber zwei Jahre waere danach weg, und niemand koennte sie neu
# bilden: sie entsteht nur, indem der Zaehler laeuft.
#
# Gesichert wird deshalb NEBEN den Datenordner, nicht hinein. Dieselbe
# Bauform wie im Spotpreis-Plugin fuer dessen history.csv.
#
# abgleich.json (ERGAENZT MIT 2.8.2) traegt fuer jede gerade laufende Regel
# den Startpunkt - Zeitpunkt und Zaehlerstand beim Einschalten
# (bin/sm_abgleich.php) - und fuer beendete Regeln das letzte Urteil. Beides
# entsteht nicht aus Messwerten neu: ohne die Datei beginnt eine laufende
# Beobachtung von vorn, und die Themen abgleich/<n>/soll, ist, fehlt stehen
# auf 0 und ok auf -1. Gemessen am 17.09.2026: die Datei fehlte nach jedem
# Upgrade (Pruefung-Smartmeter-classic-2.8.2, messe_upgrade_sicherung.sh).
#
# kosten.json wird NICHT gesichert: bin/sm_kosten.php rechnet sie bei
# jedem Lauf aus historie.csv und den Preisen des Tages ganz neu. Aus der
# alten Datei nimmt es nur dann etwas, wenn die Preisquelle nicht antwortet -
# und dann waere ein Stand von vor dem Update keine bessere Aussage als
# "unbekannt".
# ===========================================================================
HIST_QUELLE="$ARGV5/data/plugins/$ARGV3"
HIST_SICHER="$ARGV5/data/plugins/$ARGV3.upgrade_sicherung"

# ---------------------------------------------------------------------------
# EINE LIEGENGEBLIEBENE SICHERUNG WIRD NICHT UEBERSCHRIEBEN (ERGAENZT MIT
# 2.8.2, zweite Runde)
#
# postupgrade.sh raeumt diesen Ordner nur weg, wenn wirklich alles
# zurueckgespielt wurde. Blieb er nach einem missglueckten Upgrade liegen,
# schrieb der naechste Lauf hier den DANN vorhandenen Stand darueber - und
# das ist nach einem missglueckten Upgrade gerade nicht der gute: im
# Datenordner steht dann, was der Takt in der Luecke neu angelegt hat.
# Gemessen am 17.09.2026 (Pruefung-Smartmeter-classic-2.8.2,
# messe_nebenbefunde.sh, Fall P4a: der Merkinhalt MERKALT war nach dem Lauf
# nirgends mehr zu finden).
#
# Die alte Sicherung wird deshalb mit Zeitstempel beiseite gelegt und
# gemeldet; entfernt wird sie nie - es ist die Verbrauchshistorie des
# Anwenders. Laesst sie sich nicht verschieben, wird in diesem Lauf gar
# nichts gesichert: die aeltere, vollstaendigere Sicherung hat Vorrang vor
# dem duennen Stand von jetzt, und postupgrade.sh spielt sie zurueck.
# ---------------------------------------------------------------------------
# ---------- Update-Schutz (05.11.2026, Bauart Govee 0.9.34) ----------
# plugininstall.pl bricht nur bei Rueckgabewert >1 vor purge_installation ab. Die Kopie entsteht als <Ziel>.neu.<pid>, traegt 0600,
# BEVOR Inhalt hineinkommt, wird mit cmp verglichen und erst dann per mv an ihren Platz gestellt: eine heile Sicherung bleibt heil.
ZS_FEHL=""
zs_hinlegen() {   # $1 Quelle, $2 Ziel
    [ -d "$2" ] && return 1
    zs_neu="$2.neu.$$"
    rm -f "$zs_neu" 2>/dev/null
    if ( : > "$zs_neu" ) 2>/dev/null && chmod 600 "$zs_neu" 2>/dev/null \
       && cp "$1" "$zs_neu" 2>/dev/null && cmp -s "$1" "$zs_neu" \
       && mv -f "$zs_neu" "$2" 2>/dev/null; then
        return 0
    fi
    rm -f "$zs_neu" 2>/dev/null
    return 1
}
zs_sichere() {   # $1 Quelle, $2 Ziel: fehlt die Datei oder ist sie leer, ist ein Fehlschlag keiner
    [ -f "$1" ] || return 0
    zs_hinlegen "$1" "$2" && return 0
    [ -s "$1" ] || return 1
    echo "<WARNING> $(basename "$1") liess sich nicht sichern ($2)."
    ZS_FEHL="$ZS_FEHL $(basename "$1")"
    return 1
}
zs_schluss() {   # Fehlschlag gesammelt: Marke weg, Abbruch vor purge_installation
    [ -n "$ZS_FEHL" ] || return 0
    echo "<FAIL> Nicht gesichert:$ZS_FEHL - die Aktualisierung wird abgebrochen, damit der Purge die Originale nicht loescht."
    echo "<FAIL> Die bisherige Fassung bleibt installiert. Bitte Platz und Rechte unter config/plugins und data/plugins pruefen."
    rm -f "$ARGV5/data/plugins/$ARGV3.upgrade_laeuft" 2>/dev/null
    exit 2
}
SM_SICH_OK=1
if [ -d "$HIST_SICHER" ] && [ -n "$(ls -A "$HIST_SICHER" 2>/dev/null)" ]; then
	SM_BEISEITE="$HIST_SICHER.liegengeblieben-$(date '+%Y%m%d-%H%M%S' 2>/dev/null)"
	if [ ! -e "$SM_BEISEITE" ] && mv "$HIST_SICHER" "$SM_BEISEITE" 2>/dev/null; then
		echo "<WARNING> Es lag noch eine Sicherung aus einem frueheren, nicht"
		echo "<WARNING> abgeschlossenen Upgrade. Sie wird NICHT ueberschrieben,"
		echo "<WARNING> sondern beiseite gelegt: $SM_BEISEITE"
		echo "<WARNING> Bitte hineinsehen und den Ordner danach von Hand entfernen."
	else
		SM_SICH_OK=0
        ZS_FEHL="$ZS_FEHL Historie"
		echo "<WARNING> Unter $HIST_SICHER liegt eine Sicherung aus einem frueheren,"
		echo "<WARNING> nicht abgeschlossenen Upgrade, und sie liess sich nicht"
		echo "<WARNING> beiseite legen. Sie wird nicht ueberschrieben; in diesem Lauf"
		echo "<WARNING> wird nichts dazu gesichert. postupgrade.sh spielt danach den"
		echo "<WARNING> AELTEREN Stand zurueck."
	fi
fi

if [ "$SM_SICH_OK" = "1" ]; then
	mkdir -p "$HIST_SICHER" 2>/dev/null
	chmod 0700 "$HIST_SICHER" 2>/dev/null
	HIST_N=0
	# Gruppe 35 (2.8.13, N1): dazu kosten.json und kosten_historie.csv - mit dem Tagesabschluss traegt
	# kosten.json die Preise des Vortags; ein Update kurz vor Mitternacht verloere sonst einen Tag.
	for HIST_F in historie.csv historie_merker.json abgleich.json kosten.json kosten_historie.csv; do
		if [ -f "$HIST_QUELLE/$HIST_F" ]; then
			if cp -p "$HIST_QUELLE/$HIST_F" "$HIST_SICHER/$HIST_F" 2>/dev/null && cmp -s "$HIST_QUELLE/$HIST_F" "$HIST_SICHER/$HIST_F"; then
				HIST_N=$((HIST_N + 1))
			else
				echo "<WARNING> $HIST_F liess sich nicht sichern."
                ZS_FEHL="$ZS_FEHL $HIST_F"
			fi
		fi
	done
	if [ "$HIST_N" -gt 0 ]; then
		echo "<INFO> Verbrauchshistorie und Abgleich gesichert ($HIST_N Datei(en)) nach $HIST_SICHER"
	fi
fi

# ===========================================================================
# DIE VERKNUEPFUNG DES KLASSISCHEN LESERS (ERGAENZT MIT 2.8.2)
#
# Der Reiter Legacy legt fuer den eingestellten Takt eine Verknuepfung in
# system/cron/<cron.X>/ an, die auf bin/fetch.php oder
# bin/reboot_cron_runner.sh zeigt. Bis 2.8.1 hiess sie wie das Plugin - und
# purge_installation loescht beim Upgrade in allen Takt-Ordnern genau diesen
# Namen (plugininstall.pl :1554). Gemessen am 17.09.2026: nach jedem Upgrade
# war der klassische Leser still, die Einstellung sagte weiter "an"
# (Pruefung-Smartmeter-classic-2.8.2, messe_cron_kollision.sh, U1/U5).
#
# Hier wird nur FESTGEHALTEN, welche Verknuepfung jetzt liegt - erkannt am
# Ziel, nicht am Namen, damit auch die unter dem alten Namen zaehlt.
# postupgrade.sh legt genau diese unter dem neuen Namen <NAME>-legacy wieder
# an. Was vorher nicht lag, wird danach nicht eingeschaltet.
# ===========================================================================
#
# Geschrieben wird nur in eine Sicherung, die zu diesem Lauf gehoert. Liegt
# eine aeltere fest (siehe oben, SM_SICH_OK=0), bleibt sie unangetastet -
# auch mit dieser Zeile.
SM_VERWEISE="$HIST_SICHER/leser_verweise"
SM_VN=0
if [ "$SM_SICH_OK" = "1" ] && [ -n "$ARGV3" ] && [ -n "$ARGV5" ] && [ -d "$HIST_SICHER" ]; then
	rm -f "$SM_VERWEISE" 2>/dev/null
	for SM_ORDNER in cron.reboot cron.01min cron.03min cron.05min cron.10min cron.15min cron.30min cron.hourly; do
		for SM_E in "$ARGV5/system/cron/$SM_ORDNER"/*; do
			[ -L "$SM_E" ] || continue
			SM_ZIEL=$(readlink "$SM_E" 2>/dev/null)
			case "$SM_ZIEL" in
				*/bin/plugins/"$ARGV3"/fetch.php|*/bin/plugins/"$ARGV3"/reboot_cron_runner.sh)
					echo "$SM_ORDNER ${SM_ZIEL##*/}" >> "$SM_VERWEISE"
					SM_VN=$((SM_VN + 1))
					;;
			esac
		done
	done
fi
if [ "$SM_VN" -gt 0 ]; then
	echo "<INFO> Verknuepfung des klassischen Lesers festgehalten ($SM_VN): $(tr '\n' ' ' < "$SM_VERWEISE")"
fi

# ===========================================================================
# DER MERKER "vzlogger hat dieses Plugin installiert" (ERGAENZT MIT 2.8.2,
# zweite Runde)
#
# bin/vzlogger_pkg.sh legte ihn bis 2.8.1 unter
# config/plugins/<ordner>/vzlogger.installed-by-plugin ab - also IN dem
# Verzeichnis, das purge_installation bei jedem Upgrade abraeumt
# (plugininstall.pl :1629/:1631, Regeln/06). Zurueck kam er nur mit der
# Konfigurations-Sicherung; fehlte die, war er weg, und uninstall liess
# vzlogger und die fremde Paketquelle stehen, obwohl das Plugin sie
# installiert hatte. Gemessen am 17.09.2026
# (Pruefung-Smartmeter-classic-2.8.2, messe_nebenbefunde.sh, Fall P3a:
# "Merker alte Stelle: weg ... vzlogger-Paket nach uninstall: LIEGT NOCH").
#
# Seit 2.8.2 liegt er als Nachbar mit Punkt NEBEN dem Datenordner. Diese
# Zeilen holen ihn einmalig von der alten Stelle herueber - es ist das
# einzige Fenster dafuer, denn gleich danach ist das Verzeichnis fort.
# uninstall liest beide Stellen.
# ===========================================================================
SM_MERK_ALT="$ARGV5/config/plugins/$ARGV3/vzlogger.installed-by-plugin"
SM_MERK_NEU="$ARGV5/data/plugins/$ARGV3.vzlogger-installiert"
if [ -e "$SM_MERK_ALT" ] && [ ! -e "$SM_MERK_NEU" ]; then
	if touch "$SM_MERK_NEU" 2>/dev/null && [ -e "$SM_MERK_NEU" ]; then
		echo "<INFO> Merker uebernommen: vzlogger hat dieses Plugin installiert"
		echo "<INFO> ($SM_MERK_NEU). Beim Deinstallieren wird es wieder entfernt."
	else
		echo "<WARNING> Der Merker, dass dieses Plugin vzlogger installiert hat,"
		echo "<WARNING> liess sich nicht nach $SM_MERK_NEU uebernehmen."
		echo "<WARNING> Beim Deinstallieren bliebe vzlogger dann stehen."
	fi
fi

echo "<INFO> Backing up existing config files"
# Den Rueckgabewert ansehen. Bis 2.4.2 stand hier "|| true", und
# postupgrade.sh prueft danach nur, ob $SICHERUNG/config als VERZEICHNIS
# existiert - das tut es nach dem mkdir immer. Eine gescheiterte
# Sicherung wurde damit als geglueckte Rueckspielung gemeldet.
#
# ERGAENZT MIT 2.8.2, zweite Runde: der Rueckgabewert allein reicht nicht.
# Ist der Konfigurationsordner da, aber leer, glueckt "cp -a" und meldete
# bis dahin "<OK> Konfiguration gesichert" - gesichert war nichts. Gemessen
# am 17.09.2026 (messe_nebenbefunde.sh, Fall P1c). Gemeldet wird jetzt, was
# danach wirklich in der Sicherung liegt.
if cp -a "$ARGV5/config/plugins/$ARGV3/." "$SICHERUNG/config/" && diff -rq "$ARGV5/config/plugins/$ARGV3" "$SICHERUNG/config" >/dev/null 2>&1; then
	if [ -s "$SICHERUNG/config/smartmeter.cfg" ]; then
		echo "<OK> Konfiguration gesichert nach $SICHERUNG/config"
	else
		echo "<WARNING> Das Kopieren glueckte, aber in $SICHERUNG/config liegt"
		echo "<WARNING> keine smartmeter.cfg mit Inhalt - gesichert ist nichts."
		echo "<WARNING> Nach dem Update bitte die Einstellungen im Reiter"
		echo "<WARNING> Smartmeter (klassisch) nachsehen."
	fi
else
	echo "<WARNING> Die Konfiguration liess sich NICHT sichern."
    ZS_FEHL="$ZS_FEHL Konfiguration"
	echo "<WARNING> Nach dem Update bitte die Einstellungen im Reiter"
	echo "<WARNING> Smartmeter (klassisch) nachsehen."
fi

# Exit with Status 0

# ==== NETZ-EINSTELLUNGEN-UPDATE (automatisch eingefuegt, nicht doppeln) ====
# Zweitschrift NEBEN den Konfigurationsordner, zusaetzlich zur bisherigen
# Sicherung. Grund: der Installer kopiert config/* aus dem Archiv ueber
# config/plugins/<ordner> (plugininstall.pl Zeile 899, cp -r ohne -n) und
# ueberschreibt dabei die Datei des Nutzers. Bisher haing die Rettung allein
# an postupgrade.sh. Laeuft das aus irgendeinem Grund nicht durch, greift
# jetzt postinstall.sh auf diese Zweitschrift zu - sie liegt ausserhalb des
# ueberschriebenen Ordners und wird vom Installer nicht angefasst.
NETZ_BASE="${5:-$LBHOMEDIR}"
NETZ_PDIR="${3:-smartmeter-classic}"
NETZ_CFG="$NETZ_BASE/config/plugins/$NETZ_PDIR"
# ===========================================================================
# DIE ZWEITSCHRIFT WIRD NEU GEFASST (Durchgang 01.10.2026, I5; Entscheidung 1)
#
# Bis 2.8.5 wurde sie nur erneuert, wenn die Konfiguration nicht leer war -
# ohne Inhaltspruefung, an Ort und Stelle per cp -p -, und "<INFO>
# Zweitschrift ... angelegt" stand IMMER da. Fehlte smartmeter.cfg, blieb die
# Zweitschrift eines FRUEHEREN Vorgangs liegen und wurde eingespielt
# (gemessen, Installerbericht I5, U3).
#
# Jetzt: die alte Zweitschrift geht zuerst nach .alt (eingespielt wird
# daraus nie; uninstall raeumt sie ab). Die neue entsteht nur aus einer
# Datei, die ihr Merkmal traegt, ueber eine temporaere Datei (0600) und mv.
# Gemeldet wird das Ergebnis.
# ===========================================================================
sm_heil() {   # $1 Datei, $2 Merkmal: Inhalt ohne Platzhalter und Nullbytes?
    [ -s "$1" ] && grep -qF -- "$2" "$1" 2>/dev/null && ! grep -q 'REPLACEBY' "$1" 2>/dev/null \
        && [ "$(tr -d '\0' < "$1" | wc -c)" -eq "$(wc -c < "$1")" ] || return 1
    [ "$2" = "[MAIN]" ] || ! command -v php >/dev/null 2>&1 \
        || php -r 'exit(is_array(json_decode((string) @file_get_contents($argv[1]), true)) ? 0 : 1);' -- "$1" 2>/dev/null
}
# Seit 2.8.23 folgt die Zweitschrift jedem Speichern. Fehlt die Datei oder ist sie leer, beschaedigt oder abgeschnitten,
# ist die Zweitschrift der gueltige Stand.
sm_zweit_besser() {   # $1 Datei, $2 Zweitschrift, $3 Merkmal
    # Nach einem abgebrochenen Update fehlt sm_lib.php oder ist schon die neue.
    sm_lib="$NETZ_BASE/webfrontend/htmlauth/plugins/$NETZ_PDIR/sm_lib.php"
    if [ -z "${SM_MARKE_VORHER:-}" ] && [ -f "$sm_lib" ]; then
        grep -q 'function sm_zweitschrift_ziehen' "$sm_lib" 2>/dev/null || return 1
    fi
    sm_heil "$2" "$3" || return 1
    sm_heil "$1" "$3" || return 0
    sm_n=$(wc -c < "$1")
    [ -n "$(tail -c 1 "$1")" ] && [ "$sm_n" -lt $(($(wc -c < "$2") - 1)) ] && head -c "$sm_n" "$2" | cmp -s - "$1"
}
netz_zweitschrift() {
    # $1 = Dateiname im Konfigurationsordner, $2 = Merkmal (feste Zeichenfolge)
    quelle="$NETZ_CFG/$1"
    zweit="$NETZ_BASE/config/plugins/$NETZ_PDIR.backup.$1"
    if [ ! -L "$zweit" ] && sm_zweit_besser "$quelle" "$zweit" "$2"; then
        [ -s "$quelle" ] && mv -f "$SICHERUNG/config/$1" "$SICHERUNG/config/$1.kaputt" 2>/dev/null && chmod 0600 "$SICHERUNG/config/$1.kaputt" 2>/dev/null
        if zs_hinlegen "$zweit" "$SICHERUNG/config/$1"; then
            echo "<WARNING> $1 fehlt, ist leer oder beschaedigt - nach dem Update gilt der Stand der Zweitschrift."
        else
            echo "<WARNING> $1 fehlt, ist leer oder beschaedigt - das Oeffnen der Plugin-Seite holt den Stand der Zweitschrift zurueck."
        fi
        return 0
    fi
    if [ -e "$zweit" ] || [ -L "$zweit" ]; then
        rm -rf "${zweit:?}.alt" 2>/dev/null
        if mv -f "$zweit" "$zweit.alt" 2>/dev/null; then
            echo "<INFO> Die Zweitschrift $1 aus einem frueheren Vorgang liegt jetzt unter $zweit.alt."
        else
            echo "<WARNING> Die alte Zweitschrift $zweit liess sich nicht beiseitelegen."
        fi
    fi
    if [ ! -s "$quelle" ]; then
        echo "<INFO> $1 fehlt oder ist leer - keine Zweitschrift angelegt."
        return 0
    fi
    if ! grep -q 'REPLACEBY' "$quelle" 2>/dev/null && ! sm_heil "$quelle" "$2"; then
        echo "<WARNING> $1 ist beschaedigt oder traegt das Merkmal $2 nicht - keine Zweitschrift angelegt."
        return 0
    fi
    # Gruppe 35 (2.8.13, T1-1 B/E1): eine Datei mit Platzhalter ist die Werkseinstellung, keine
    # Einstellung dieser Anlage - sie wird nie Zweitschrift.
    if grep -q 'REPLACEBY' "$quelle" 2>/dev/null; then
        echo "<WARNING> $1 traegt noch Platzhalter (REPLACEBY...) - keine Zweitschrift angelegt."
        return 0
    fi
    tmp="$zweit.tmp.$$"
    if zs_hinlegen "$quelle" "$zweit"; then
        echo "<OK> Zweitschrift $1 angelegt."
    else
        rm -f "$tmp" 2>/dev/null
        echo "<WARNING> Die Zweitschrift $1 liess sich nicht anlegen."
        ZS_FEHL="$ZS_FEHL $1"
    fi
}

# Die Konfiguration traegt das Zugriffstoken. NICHT MITGELIEFERT sind
# vzlogger.json und vzlogger.conf - und gerade deshalb die wichtigen: das
# Archiv liefert sie nie, geloescht werden sie vom Installer trotzdem.
netz_zweitschrift smartmeter.cfg "[MAIN]"
netz_zweitschrift vzlogger.json '"enabled"'
netz_zweitschrift vzlogger.conf '"meters"'

zs_schluss
# [upgrade_daten] Gemeinsamer Baustein (Werkzeuge/gemeinsam/upgrade_daten.sh): den ganzen Datenordner
# [upgrade_daten] neben den Ordner sichern; misslingt das, bricht die Aktualisierung mit Rueckgabe 2 ab.
if [ -f "$(dirname "$0")/upgrade_daten.sh" ] && . "$(dirname "$0")/upgrade_daten.sh"; then
    upgrade_daten_sichern "$UPGD_ORDNER" "$UPGD_WURZEL" || exit 2
else
    echo "<FAIL> Der Baustein upgrade_daten.sh fehlt neben $(basename "$0") - die Aktualisierung wird abgebrochen,"
    echo "<FAIL> die bisherige Fassung bleibt installiert."
    exit 2
fi
exit 0
