#!/usr/bin/env zsh

if [[ -f $HOME/.zshrc ]]; then
    source $HOME/.zshrc;
fi

#
# Disable aliases so the script always runs the default commands
#
unsetopt aliases

#
# - run this script with "zsh macsetup.sh"
# - to erase correctly previous laptop disk, use the command: "diskutil secureErase 4 /dev/disk0"
#

#########################
#                       #
# Script Configurations #
#                       #
#########################

username="fharper"
timemachine="//$username@synology/Time%20Machine%20Backup"

#
# Homebrew asks for confirmation before each install by default: answer yes for the whole script
#
export HOMEBREW_NO_ASK=1

#
# Load the colors function from ZSH
#
autoload colors; colors

#
# Pause the script until the user hit ENTER & display information to the user
#
# @param message for the user
#
function pausethescript {
    echo "\n"$fg[yellow]"$1"$reset_color
    echo "\nPress ENTER to continue the installation script"
    read -r < /dev/tty
}

#
# Open file without knowing their exact file name.
#
# @param part of the file name
#
function openfilewithregex {
    local file=$(findfilewithregex "$1")
    open "${file}"
    pausethescript "Wait for the $file installtion to end before continuing."
    rm "${file}"
}

#
# Find a filename without knowing the exact file name
#
# @param part of the file name
#
function findfilewithregex {
    echo $(find . -maxdepth 1 -execdir echo {} ';'  | grep "$1")
}

#
# Detect if a GUI application has been installed
#
# @param the application name
#
# @return true if installed, false if not
#
function isAppInstalled {
    if [[ $(mdfind "kMDItemContentType == 'com.apple.application-bundle' && kMDItemFSName == '$1*.app'c" | head -n 1) ]]; then
        echo $fg[green]"Skipped $fg[blue]$1$fg[green] already installed"$reset_color
    else
        return 1
    fi
}

#
# Stop the script when an installation fails, so the error stays on screen and later steps don't run without it
#
# @param what failed
#
function stopOnFailure {
    echo $fg[red]"$1 failed: fix the error above, then run the script again"$reset_color
    exit 1
}

#
# Install a Homebrew Keg, if not already installed
#
# @param the application name
# @param --restore to restore its settings with Mackup right after the install (--restore=<name> when Mackup's name is different)
#
function installkeg {
    local restore
    zparseopts -D -E -F -- -restore::=restore || return 1

    if ! brew list --formula --versions "${1:t}" > /dev/null; then
        echo $fg[blue]"Starting the installation of $1"$reset_color
        if [[ "$1" = */*/* ]]; then
            brew trust --formula "$1"
        fi
        brew install "$1" || stopOnFailure "The installation of $1"
        restoreAfterInstall "$restore" "$1"
    else
	    echo $fg[green]"Skipped $fg[blue]$1$fg[green] already installed"$reset_color
        return 1
    fi
}

#
# Install a Homebrew font, if not already installed
#
# @param the font name
#
function installfont {
    if brew list --cask --versions "$1" &>/dev/null; then
        echo $fg[green]"Skipped $fg[blue]$1$fg[green] already installed"$reset_color
    else
        echo $fg[blue]"Starting the installation of $1"$reset_color
        brew install --cask "$1" || stopOnFailure "The installation of $1"
    fi
}

#
# Detect if a Node.js package has been installed globally
#
# @param the package name
#
# @return true if installed, false if not
#
function isNodePackageInstalled {
    if npm list -g $1 --depth=0 > /dev/null; then
        echo $fg[green]"Skipped $fg[blue]$1$fg[green] already installed"$reset_color
    else
        return 1
    fi
}

#
# Install the Node.js package globally, if not already installed
#
# @param Node.js package name
# @param --restore to restore its settings with Mackup right after the install (--restore=<name> when Mackup's name is different)
#
function installNodePackages {
    local restore
    zparseopts -D -E -F -- -restore::=restore || return 1

    if ! isNodePackageInstalled $1; then
        echo $fg[blue]"Starting the installation of $1"$reset_color
        npm install -g "$1" || stopOnFailure "The installation of $1"
        rehash
        restoreAfterInstall "$restore" "$1"
    else
        return 1
    fi
}

#
# Install a Homebrew Cask, if not already installed
#
# @param the cask name
# @param the application name (if different from cask name)
# @param --restore to restore its settings with Mackup right after the install (--restore=<name> when Mackup's name is different)
#
function installcask {
    local restore
    zparseopts -D -E -F -- -restore::=restore || return 1

    local appName="$2"

    if [[ "$appName" = "" ]] ; then
        appName="$1"
    fi

    if ! isAppInstalled $appName; then
        echo $fg[blue]"Starting the installation of $appName"$reset_color
        if [[ "$1" = */*/* ]]; then
            brew trust --cask "$1"
        fi
        brew install --cask $1 || stopOnFailure "The installation of $appName"
        jq -r '.uninstall_artifacts[]?.app[]? | strings' "$(brew --prefix)/Caskroom/${1:t}/.metadata/INSTALL_RECEIPT.json" 2>/dev/null | while read -r app; do
            xattr -dr com.apple.quarantine "/Applications/${app:t}"
        done
        restoreAfterInstall "$restore" "$1"
    else
       return 1
    fi
}

#
# Install a App Store application, if not already installed
#
# @param the application ID
# @param --restore to restore its settings with Mackup right after the install (--restore=<name> when Mackup's name is different)
#
function installFromAppStore {
    local restore
    zparseopts -D -E -F -- -restore::=restore || return 1

    if ! isAppInstalled $1; then
        echo $fg[blue]"Starting the installation of $1"$reset_color
        mas install "$2" || stopOnFailure "The installation of $1"
        restoreAfterInstall "$restore" "$1"
    else
        return 1
    fi
}

#
# Obtain the full path of a GUI application
#
# @param the application name
#
# @return the full path of the application, empty if it does not exist
#
function getAppFullPath {
    mdfind -name 'kMDItemFSName=="'"$1"'.app"' -onlyin /Applications -onlyin /System/Applications
}

#
# Detect if a CLI application has been installed
#
# @param the application name
#
# @return true if installed, false if not
#
function isCLAppInstalled {
    if whence -pa "$1" | grep -qvE '^/(usr/)?s?bin/'; then
        echo $fg[green]"Skipped $fg[blue]$1$fg[green] already installed"$reset_color
    else
        return 1
    fi
}

#
# Install a Python package, if not already installed
#
# @param the package name
#
function installPythonPackage {
    local package=$(pip list | grep -i "$1")

    if [[ -n "$package" ]]; then
        echo $fg[green]"Skipped $fg[blue]$1$fg[green] already installed"$reset_color
    else
        echo $fg[blue]"Installing the Python package $1"$reset_color
        pip install "$1" || stopOnFailure "The installation of $1"
    fi
}

#
# Install a Python application, if not already installed
#
# @param the application name
# @param --restore to restore its settings with Mackup right after the install (--restore=<name> when Mackup's name is different)
#
function installPythonApp {
    local restore
    zparseopts -D -E -F -- -restore::=restore || return 1

    if pipx list --short 2>/dev/null | grep -qi "^$1 "; then
        echo $fg[green]"Skipped $fg[blue]$1$fg[green] already installed"$reset_color
        return 1
    else
        echo $fg[blue]"Installing the Python application $1"$reset_color
        pipx install "$1" || stopOnFailure "The installation of $1"
        restoreAfterInstall "$restore" "$1"
    fi
}

#
# Download an Ollama model, if not already downloaded
#
# @param the model name
#
function pullOllamaModel {
    if ollama show "$1" &>/dev/null; then
        echo $fg[green]"Skipped $fg[blue]$1$fg[green] already downloaded"$reset_color
    else
        echo $fg[blue]"Starting the download of $1"$reset_color
        ollama pull "$1" || stopOnFailure "The download of $1"
    fi
}

#
# Display why sudo is needed so it's clear to the user
#
# @param the command to be executed with sudo
#
function sudo {
    echo $fg[blue]"The script needs to use root (sudo) to run the $fg[green]$@$fg[blue] command"$reset_color
    command sudo $@
}

#
# Mount the latest Time Machine backup from the Synology, read-only
#
# @param the folder to mount the backup in
#
# Notes: asks for the Synology password, then the Mac one for sudo
#
function mountTimeMachineBackup {
    local share=/private/tmp/timemachine-share
    mkdir -p $share $1

    # Connect to the Time Machine share on the Synology
    mount -t smbfs -o nobrowse "$timemachine" $share

    # Pick the Mac backup to use, automatically when there is only one
    local sparsebundle=$share/$(gum choose --select-if-one $share/*.sparsebundle(:t))

    # Attach the backup disk image, read-only, and get its APFS volume
    local volume=$(diskutil image attach --readOnly --mountOptions nobrowse "$sparsebundle" | tail -1 | awk '{print $1}')

    # Each backup is an APFS snapshot of the volume: mount the latest one
    local snapshot=$(diskutil apfs listSnapshots $volume | awk -F': *' '/Name:/{print $2}' | sort | tail -1)
    sudo mount_apfs -o ro,nobrowse -s $snapshot $volume $1
}

#
# Unmount the Time Machine backup mounted by mountTimeMachineBackup
#
# @param the folder the backup is mounted in
#
function unmountTimeMachineBackup {
    if mount | grep -q " on $1 "; then
        # The snapshot is mounted from the APFS volume of the backup disk image
        local volume=$(mount | awk -v folder="$1" '$3 == folder {sub(/.*@/, "", $1); print $1}')

        sudo umount $1
        diskutil eject $volume
        umount /private/tmp/timemachine-share
    fi
}

#
# Restore a specific application settings with Mackup from the latest Time Machine backup
#
# @param the application name from Mackup
# @param --overwrite to also replace the files already on this Mac, like the default ones an install creates.
#        Without it, only the missing files are restored, and nothing when none is missing.
#
function restoreAppSettings {
    local backup=/private/tmp/timemachine-backup
    local config=$HOME/.mackup-timemachine.cfg
    local answer=--force-no

    if ! mount | grep -q " on $backup "; then
        mountTimeMachineBackup $backup

        # Point Mackup at your home folder inside the backup
        local users=($backup/*.backup/Data/Users)
        echo "[storage]\nengine = file_system\npath = $users\ndirectory = $username" > $config
    fi

    # Mackup reads custom application definitions from the local ~/.mackup
    if [[ $1 != mackup && ! -d $HOME/.mackup ]]; then
        restoreAppSettings mackup
    fi

    if [[ $2 == --overwrite ]]; then
        answer=--force
    else
        # Only restore when a file in the backup isn't on this Mac yet
        local backupHome=($backup/*.backup/Data/Users/$username)
        local files
        local file
        local missing=()

        files=$(mackup --config-file=$config show "$1") || return 1

        for file in ${(f)"$(print -r -- $files | sed -n 's/^ - //p')"}; do
            if [[ -e $backupHome/$file && ! -e $HOME/$file ]]; then
                missing+=$file
            fi
        done

        if (( ! $#missing )); then
            echo $fg[green]"Skipped $fg[blue]$1 settings$fg[green] already restored"$reset_color
            return 1
        fi
    fi

    # Mackup asks before replacing a file already on this Mac: yes with --overwrite, no without
    echo $fg[blue]"Starting the restore of $1 settings"$reset_color
    mackup $answer --config-file=$config restore "$1"
}

#
# Restore the settings of an application an install function just installed, when it was given --restore
#
# @param the --restore option given to the install function, if any (--restore=<name> when Mackup's name is different)
# @param the name given to the install function
#
function restoreAfterInstall {
    case $1 in
        --restore) restoreAppSettings ${2:t:l} --overwrite ;;
        --restore=*) restoreAppSettings ${1#--restore=} --overwrite ;;
    esac

    # The install worked even when the restore didn't (Mackup printed why), so the step's next commands still run
    return 0
}

#
# Download an iCloud Drive folder, so the app using it finds every file at its first launch
#
# @param the folder, relative to iCloud Drive
#
function downloadFromiCloud {
    local folder="$HOME/Library/Mobile Documents/com~apple~CloudDocs/$1"
    local file

    if [[ ! -d $folder ]]; then
        pausethescript "Wait for the $1 folder to show in iCloud Drive in Finder before continuing."
        [[ -d $folder ]] || stopOnFailure "The download of $1 from iCloud Drive"
    fi

    echo $fg[blue]"Starting the download of $1 from iCloud Drive"$reset_color
    # Reading a cloud-only file makes iCloud download it
    for file in "$folder"/**/*(.ND); do
        cat "$file" > /dev/null || stopOnFailure "The download of $file"
    done

    if [[ -n $(find "$folder" -flags +dataless) ]]; then
        stopOnFailure "The download of $1 from iCloud Drive"
    fi
}

#
# Install the application from PKG inside of a DMG
#
# @param DMG filename
#
function installPKGfromDMG {
    hdiutil attach "$1" || stopOnFailure "Opening ${1:t}"
    local volume="/Volumes/$(hdiutil info | grep /Volumes/ | sed 's@.*\/Volumes/@@' | tail -1)"
    local pkg=$(command ls "$volume" | grep .pkg)

    installPKG "$volume/$pkg"

    hdiutil detach "$volume"
    rm "$1"
}

# Install the application from a PKG
#
# @param DMG filename
#
function installPKG {
    echo $fg[blue]"Starting the installation of ${1:t}"$reset_color

    if ! sudo installer -pkg "$1" -target /; then
        # A PKG opened from a DMG: unmount it before stopping
        if [[ "$1" == "/Volumes/"* ]]; then
            hdiutil detach "${1:h}"
        fi
        stopOnFailure "The installation of ${1:t}"
    fi

    # Cannot delete the pkg from inside a volume (happen when run from installPKGfromDMG)
    if [[ "$1" != "/Volumes/"* ]]; then
        rm "$1"
    fi
}

#
# Install the application from a DMG image when you just need to move the
# application into the macOS Applications folder
#
# @param DMG filename
# @param delete the DMG or not
#
function installDMG {
    echo $fg[blue]"Starting the installation of ${1:t}"$reset_color
    local attach
    attach=$(hdiutil attach "$1") || stopOnFailure "Opening ${1:t}"
    local volume=$(echo "$attach" | grep -E '/Volumes/' | sed 's/^.*\t//')
    local app=$(command ls "$volume" | grep .app)

    if ! mv "$volume/$app" /Applications; then
        hdiutil detach "$volume"
        stopOnFailure "The installation of $app"
    fi

    hdiutil detach "$volume"

    if [[ "$2" = "true" ]]; then
        rm "$1"
    fi
}

#
# Reload .zshrc in the current shell
#
function reload {
    if [[ -f $HOME/.zshrc ]]; then
        source $HOME/.zshrc;
    fi
}

#
# Give Full Disk Access Permission for a specific application
#
# @param app name
#
function giveFullDiskAccessPermission {
    askForPermission "Privacy_AllFiles" "Full Disk Access" "$1"
}

#
# Give Screen Recording Permission for a specific application
#
# @param app name
#
function giveScreenRecordingPermission {
    askForPermission "Privacy_ScreenCapture" "Screen & System Audio Recording" "$1"
}

#
# Give Accessibility Permission for a specific application
#
# @param app name
#
function giveAccessibilityPermission {
    askForPermission "Privacy_Accessibility" "Device Control and Data Access" "$1"
}

#
# Open the System Settings privacy section & wait for the permission to be given
#
# @param System Settings privacy section anchor
# @param permission name, as shown in System Settings
# @param app name
#
function askForPermission {
    open "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?$1"

    local app=$(getAppFullPath "$3" | head -n 1)
    if [[ -n "$app" ]]; then
        open -R "$app"
    else
        open /Applications
    fi

    pausethescript "Drag $3 from the Finder window into the $2 list in System Settings (or turn it on if it's already there) before continuing"
}

#
# Add an application to the login items
#
# @param app name
#
function addLoginItem {
    until loginitems -a "$1"; do
        pausethescript "$1 was not added to the login items: once you continue, click Allow when macOS asks to control System Events (if it doesn't ask, turn on System Events for your terminal in System Settings > Privacy & Security > Automation)"
    done
}

#
# Run the 1Password CLI, and pause until it answers (1Password may be locked)
#
# @param the op arguments
#
function read1Password {
    local output
    until output=$(op "$@"); do
        pausethescript "1Password didn't answer to: op $*. Unlock it, then continue to try again" >&2
    done
    if [[ -n "$output" ]]; then
        print -r -- "$output"
    fi
}

#
# Get the license key from 1Password & copy it to the clipboard
#
# @param the application we want the license key
#
function getLicense {
    read1Password item get "$1" --fields label="license key" | pbcopy
    pausethescript "Add the license key from the clipboard to $1 before continuing"
}

#
# Get the license file from 1Password & open it
#
# @param the application we want the license key
# @param the filename of the license (will automate that when 1Password let you get the document file name)
#
function getLicenseFile {
    read1Password document get "$1" --output="$2"
    open "$2"
    pausethescript "Wait for $1 license to be added properly"
    rm "$2"
}

#
# Remove an application from the Dock, if it's there
#
# @param the application we want to remove
#
function removeAppFromDock {
    if dockutil --find "$1" &> /dev/null; then
        echo $fg[blue]"Removing $1 from the Dock. The Dock will flash, it's normal."$reset_color
        dockutil --remove "$1" --allhomes
	sleep 2
    else
        echo $fg[green]"Skipped removing $fg[blue]$1$fg[green] as it's already deleted from the Dock"$reset_color  >&2
    fi
}

#
# Replace the Finder sidebar favorites with the given folders, in that order
#
# @param the folders
#
function setFinderSidebarFavorites {
    echo $fg[blue]"Starting the Finder sidebar favorites configuration"$reset_color

    # sbedit --removeAll exits 0 even when it can't save the change
    if ! sbedit --removeAll >/dev/null || [[ -n "$(sbedit --list)" ]]; then
        stopOnFailure "Removing the Finder sidebar favorites"
    fi

    local folder
    for folder in "$@"; do
        sbedit --add "$folder" >/dev/null || stopOnFailure "Adding ${folder:t} to the Finder sidebar"
    done

    # Without a reload, the running sidebar service overwrites the change at the next restart
    if pgrep -qx sharedfilelistd; then
        sbedit --reload >/dev/null
    fi
}

#
# Turn off a macOS keyboard shortcut
#
# @param the shortcut ID in com.apple.symbolichotkeys
# @param the shortcut, for the message
#
function turnOffShortcut {
    echo $fg[blue]"Turning off $2"$reset_color
    defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$1" "<dict><key>enabled</key><false/></dict>"
    /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
}

#
# Change a macOS setting with defaults write, if it's not already set
#
# @param the setting, for the messages
# @param the defaults write arguments: the domain, the key, then the value with its type (like -bool false)
#
function setMacOsSetting {
    local setting=$1
    local value=${@[-1]}
    shift

    # defaults read shows a boolean as 1 or 0
    if [[ ${@[-2]} == -bool* ]]; then
        [[ ${value:l} == (true|yes) ]] && value=1 || value=0
    fi

    if [[ "$(defaults read "$1" "$2" 2>/dev/null)" == "$value" ]]; then
        echo $fg[green]"Skipped $fg[blue]$setting$fg[green] as it's already configured"$reset_color
    else
        echo $fg[blue]"Starting the configuration of $setting"$reset_color
        defaults write "$@"
    fi
}

#
# Confirm running or not the command
#
# @param the text for the confirmation
# @param the command to run if accepted
#
function confirm {
    vared -p "$1 [y/N]: " -c ANSWER
    if [[ "$ANSWER" = "Y" ]] || [[ "$ANSWER" = "y" ]] || [[ "$ANSWER" = "yes" ]] || [[ "$ANSWER" = "YES" ]]; then
        eval $2
    fi
}

#
# Remove a pre-installed application
#
# @param application name
#
function removeApp {

    local app=$(getAppFullPath "$1")

    if [[ "$app" ]]; then
        echo $fg[blue]"Removing $1 from your computer."$reset_color
        sudo rm -rf "$app"
    else
        echo $fg[green]"Skipped removing $fg[blue]$1$fg[green] as it's already deleted"$reset_color  >&2
    fi
}

#
# Display the section information for the script section being run
#
# @param section name
#
function displaySection {
    local length=${#1}+4

    print "\n"

    for (( i=1; i<=$length; i++ )); do
        print -n "$fg[magenta]#";
    done

    print -n "\n#"

    for (( i=1; i<=$length-2; i++ )); do
        print -n " ";
    done

    print "#"

    print "# $1 #"

    print -n "#"

    for (( i=1; i<=$length-2; i++ )); do
        print -n " ";
    done

    print "#"

    for (( i=1; i<=$length; i++ )); do
        print -n "#";
    done

    print "\n$reset_color"
}

#
# Install a Rust application, if not already installed
#
# @param the application name
# @param --restore to restore its settings with Mackup right after the install (--restore=<name> when Mackup's name is different)
#
function installRustApp {
    local restore
    zparseopts -D -E -F -- -restore::=restore || return 1

    local package=$(cargo install --list | grep "$1")

    if [[ -n "$package" ]]; then
        echo $fg[green]"Skipped $fg[blue]$1$fg[green] already installed"$reset_color
        return 1
    else
        echo $fg[blue]"Installing the Rust application $1"$reset_color
        cargo install "$1" || stopOnFailure "The installation of $1"
        reload
        restoreAfterInstall "$restore" "$1"
    fi
}

#
# Install asdf plugin, and a specific version of the plugin while setting it as the global version
#
# @param plugin name
# @param version of the plugin to instal
#
# Notes: the global is set in .tool-versions in the home directory
#
function installAsdfPlugin {
    local lang="$1"
    local version="$2"

    if asdf plugin list 2>/dev/null | grep -q "$lang"; then
        echo $fg[green]"Skipped $fg[blue]asdf$fg[green] plugin $fg[blue]$lang$fg[green] already installed"$reset_color
    else
        echo $fg[blue]"Installing the $fg[green]asdf$fg[blue] plugin $fg[green]$lang$fg[blue] version $fg[green]$version"$reset_color

        #Install the plugin and the required version
        asdf plugin add "$lang" || stopOnFailure "The installation of the asdf plugin $lang"
        asdf install $lang $version || stopOnFailure "The installation of $lang $version"

        #Update .tool-versions
        asdf set --home $lang $version
        sort -o /Users/fharper/.tool-versions /Users/fharper/.tool-versions

        reload
    fi
}

#
# Install Go applications
#
# @param application name
# @param version of the application (default to latest)
# @param --restore to restore its settings with Mackup right after the install (--restore=<name> when Mackup's name is different)
#
function installGoApp {
    local restore
    zparseopts -D -E -F -- -restore::=restore || return 1

    if isCLAppInstalled ${1:t}; then
        return 1
    else
        version=$2
        if [[ "$version" = "" ]]; then
            version="latest"
        fi

        echo $fg[blue]"Installing the version $fg[green]$version$fg[blue] of the Go application $fg[green]$1"$reset_color
        go install "$1"@"$version" || stopOnFailure "The installation of $1"
        asdf reshim golang
        restoreAfterInstall "$restore" "$1"
    fi
}

#
# Install an application or a plugin by cloning its Git repository, if not already installed
#
# @param the repository URL
# @param the folder to clone it into
#
function installFromGit {
    if [[ -d "$2" ]]; then
        echo $fg[green]"Skipped $fg[blue]${2:t}$fg[green] already installed"$reset_color
        return 1
    fi

    echo $fg[blue]"Starting the installation of ${2:t}"$reset_color
    command git clone "$1" "$2" || stopOnFailure "The installation of ${2:t}"
}

#
# Download an asset from the latest release of a GitHub repository
#
# @param the repository, like fabienconus/sidebar-editor
# @param the file to save it as
# @param optional lastversion options picking one asset, like --filter '\.dmg$'
#
function downloadLatestRelease {
    local url
    url=$(lastversion "$1" --assets "${@:3}") || stopOnFailure "Finding the latest release of $1"

    if [[ -z "$url" || "$url" == *$'\n'* ]]; then
        echo "${url:-No asset found}"
        stopOnFailure "Picking one asset from the latest release of $1"
    fi

    curl -fsSL "$url" --output "$2" || stopOnFailure "The download of ${2:t}"
}

#
# Download a zip file and extract it in the current folder
#
# @param the URL of the zip file, or a GitHub repository (like fharper/rain) for the zip in its latest release
# @param optional lastversion options picking one asset, like --filter Icons.zip
#
function downloadZip {
    local folder=$(mktemp -d)
    local zip="$folder/${${1:t}%.zip}.zip"

    if [[ "$1" == *://* ]]; then
        curl -fsSL "$1" --output "$zip" || stopOnFailure "The download of ${zip:t}"
    else
        downloadLatestRelease "$1" "$zip" "${@:2}"
    fi

    ditto -x -k "$zip" . || stopOnFailure "Extracting ${zip:t}"
    rm -rf "$folder"
}

#
# Check if a specific account exist in the Internet Accounts settings of macOS
#
# @param the Internet Account name
#
# @return true if it exist, false if not
#
function isInternetAccountExists {
  local result=$(sqlite3 -readonly "$HOME/Library/Accounts/Accounts4.sqlite" "SELECT ZUSERNAME FROM ZACCOUNT WHERE ZUSERNAME LIKE '%$1%' COLLATE NOCASE LIMIT 1;")

  [[ -n "$result" ]]
}

#
# Exclude a folder or file from Time Machine backups, if not already excluded
#
# @param the name of what is excluded, for the messages
# @param the full path to exclude
#
function excludeFromTimeMachine {
    if plutil -extract SkipPaths xml1 -o - /Library/Preferences/com.apple.TimeMachine.plist 2>/dev/null | grep -qF "<string>$2</string>"; then
        echo $fg[green]"Skipped $fg[blue]$1$fg[green] already excluded from Time Machine"$reset_color
    else
        echo $fg[blue]"Excluding $1 from Time Machine"$reset_color
        sudo tmutil addexclusion -p "$2"
    fi
}


############################
#                          #
# Utils to run this script #
#                          #
# (the order is important) #
#                          #
############################

displaySection "Utils to run this script"

#
# iCloud Drive
#
# Turned on first, so everything in it syncs while the rest of the script runs
#
if [[ ! -d "$HOME/Library/Mobile Documents/com~apple~CloudDocs" ]]; then
    open "x-apple.systempreferences:com.apple.systempreferences.AppleIDSettings"
    pausethescript "Sign in to your Apple Account in System Settings, then turn on iCloud Drive (iCloud, Drive, Sync this Mac) before continuing."
else
    echo $fg[green]"Skipped $fg[blue]iCloud Drive$fg[green] already turned on"$reset_color
fi

#
# Rosetta2
#
# Run x86_64 app on arm64 chip
#
# https://developer.apple.com/documentation/apple_silicon/about_the_rosetta_translation_environment
#
# Notes
#  - You may get a "Package Authoring Error" even if the installation worked (https://discussions.apple.com/thread/253780410)
#
if [[ -z $(pgrep oahd) ]]; then
    /usr/sbin/softwareupdate --install-rosetta --agree-to-license
else
    echo $fg[green]"Skipped $fg[blue]Rosetta 2$fg[green] already installed"$reset_color
fi

#
# Xcode Command Line Tools
#
# Command line XCode tools & the macOS SDK frameworks and headers
#
# https://developer.apple.com/xcode
#
if [[ $(xcode-select -p 2>&1 | grep "Unable to get active developer directory") ]]; then
    xcode-select --install >/dev/null 2>&1
    pausethescript "Wait for the XCode Tools installation to finish before continuing."
else
    echo $fg[green]"Skipped $fg[blue]Xcode Command Line Tools$fg[green] already installed"$reset_color
fi

#
# Homebrew + brew-cask-upgrade
#
# macOS package manager
# CLI for upgrading outdated Homebrew Casks
#
# https://github.com/Homebrew/brew
# https://github.com/buo/homebrew-cask-upgrade
#
if ! isCLAppInstalled brew; then
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    # Needed once here since we didn't restore & source $HOME/.zshrc yet, but we need Homebrew
    eval "$(/opt/homebrew/bin/brew shellenv)"

    brew analytics off
    brew trust buo/cask-upgrade
    brew tap buo/cask-upgrade
fi

#
# Mackup
#
# Sync applications settings with any file sync services
#
# https://github.com/lra/mackup
#
# Notes: needed right after Homebrew so configurations files can be restored
#
installkeg mackup

#
# Tailscale
#
# Mesh VPN and Zero Trust networking platform
#
# https://tailscale.com
#
# Notes: needed before restoring settings from the Time Machine backup on the Synology
#
if ! isAppInstalled Tailscale; then
    installcask tailscale-app Tailscale
    open -a Tailscale
    pausethescript "Allow Tailscale's VPN configuration and sign in before continuing"
fi

#
# Gum
#
# Utils for Shell Scripts
#
# https://github.com/charmbracelet/gum
#
# Notes: needed before the first restore, to pick the Mac backup
#
installkeg gum

#
# zsh configuration
#
# .zshrc, aliases, history, secrets and the sudo password helper from the Time Machine backup
#
# Notes
#   - Needed before every install after this one, so each tool gets its PATH and settings
#
restoreAppSettings zsh
restoreAppSettings zsh-files

# Mackup restores files without the execute permission
chmod u+x $HOME/.sudo-askpass

reload

#
# Oh My Zsh
#
# Zsh configurations framework & management
#
# https://github.com/ohmyzsh/ohmyzsh
#
if [[ ! -d $HOME/.oh-my-zsh ]]; then
    echo $fg[blue]"Starting the installation of Oh My Zsh"$reset_color
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended --keep-zshrc
else
    echo $fg[green]"Skipped $fg[blue]Oh My Zsh$fg[green] already installed"$reset_color
fi

#
# evalcache
#
# Zsh plugin to cache the output of a binary initialization command
#
# https://github.com/mroth/evalcache
#
installFromGit https://github.com/mroth/evalcache $HOME/.oh-my-zsh/custom/plugins/evalcache

#
# zsh-tab-title
#
# A ZSH plugin to set the terminal tab title according to current directory or running process
#
# https://github.com/trystan2k/zsh-tab-title
#
installFromGit https://github.com/trystan2k/zsh-tab-title $HOME/.oh-my-zsh/custom/plugins/zsh-tab-title

#
# Coreutils
#
# Basic file, shell and text manipulation utilities
#
# https://www.gnu.org/software/coreutils/
#
# Notes
# - Needed for shuf, which is used in the espanso trigger "":randomtime".
# - Needed for shuf, which is used in random quotes. So needed before it.
# - Needed for gshred, which I use to shred files.
#
installkeg coreutils

#
# lolcrab
#
# Display any terminal output in rainbows colors
#
# https://github.com/mazznoer/lolcrab
#
# Notes: needed before the ZSH Random Quotes plugin
#
installkeg lolcrab

#
# ZSH Random Quotes plugin
#
# Homemade random quotes plugin
#
# Not published yet
#
if [[ ! -d "/Users/fharper/.oh-my-zsh/plugins/random-quotes" ]]; then
    echo $fg[blue]"Starting the installation of ZSH Random Quotes plugin"$reset_color
    restoreAppSettings random-quotes
    ln -s /Users/fharper/Documents/code/random-quotes /Users/fharper/.oh-my-zsh/plugins/
else
    echo $fg[green]"Skipped $fg[blue]ZSH Random Quotes plugin $fg[green]already installed"$reset_color
fi

#
# starship
#
# The minimal, blazing-fast, and infinitely customizable prompt for any shell
#
# https://github.com/starship/starship
#
# Notes: need to be after Oh My Zsh
#
installkeg starship --restore

#
# Load Oh My Zsh
#
# Reload the zsh configuration now that Oh My Zsh and its plugins are installed
#
echo $fg[blue]"Loading Oh My Zsh and its plugins"$reset_color
reload

#
# asdf
#
# Version manager with support for everything
#
# https://github.com/asdf-vm/asdf
#
# Notes
#  - Needed before Python
#
# Help
#  - To list all available versions for a language, use: asdf list all nodejs
#  - To install a language version, use: asdf install nodejs 22.4.1
#
if ! isCLAppInstalled asdf; then
    installkeg asdf
    reload
fi

#
# Python
#
# Python SDK
#
# https://www.python.org
#
# Notes
#   - Needed before PipX
#
installAsdfPlugin python 3.13.18

#
# PipX
#
# Isolated Environments Pip alternative for app (not packages)
#
# https://github.com/pypa/pipx
#
# Notes
#   - Needed before lastversion
#
installkeg pipx

#
# lastversion
#
# CLI to get latest GitHub Repo Release assets URL
#
# https://github.com/dvershinin/lastversion
#
# Notes
#   - Needed before Dockutil
#
installPythonApp lastversion

#
# gsed
#
# GNU sed which support extended regular expressions
#
# https://www.gnu.org/software/sed/
#
installkeg gsed

#
# Go
#
# Go programming language
#
# https://golang.org
#
installAsdfPlugin golang 1.24.13

#
# Dockutil
#
# Utility to manage macOS Dock items
#
# https://github.com/kcrawford/dockutil
#
# Notes
#  - Needed before Ghostty
#
installkeg dockutil

#
# Ghostty
#
# Terminal
#
# https://github.com/ghostty-org/ghostty
#
if installcask ghostty --restore; then
    giveFullDiskAccessPermission Ghostty
    dockutil --add /Applications/Ghostty.app/ --allhomes

    # No more last login message
    touch ~/.hushlogin
fi

#
# Continue in Ghostty
#
# Rest of the installation runs in Ghostty
#
if [[ $TERM_PROGRAM != ghostty ]]; then
    pausethescript "The installation continues in Ghostty: Terminal will quit, so finish anything else you're doing in it first"
    open -na Ghostty --args -e zsh -c "${0:A}; exec zsh"
    nohup zsh -c "sleep 2; pkill -x Terminal" >/dev/null 2>&1 &!
    exit 0
else
    echo $fg[green]"Skipped $fg[blue]switch to Ghostty$fg[green] already running in Ghostty"$reset_color
fi

#
# Git Large File Storage
#
# Git extension for versioning large files
#
# https://github.com/git-lfs/git-lfs
#
# Notes: needed before Git
#
installkeg git-lfs

#
# diff-so-fancy
#
# better looking git diff
#
# https://github.com/so-fancy/diff-so-fancy
#
# Notes: needed before Git
#
installkeg diff-so-fancy

#
# Git
#
# File versioning
#
# https://github.com/git/git
#
if installkeg git --restore=githooks; then
    # Mackup restores files without the execute permission
    chmod u+x $HOME/.git/hooks/*

    restoreAppSettings git
fi

#
# 1Password
#
# Password manager
#
# https://1password.com
#
# Notes: needed before 1Password CLI
#
if installcask 1password; then
    giveScreenRecordingPermission 1Password
    dockutil --add /Applications/1Password.app --allhomes
fi

#
# 1Password CLI
#
# CLI for 1Password
#
# https://1password.com/downloads/command-line/
#
# Notes: needed before Vundle (SSH agent) and Alfred
#
if ! isCLAppInstalled op; then
    installcask 1password-cli
    open -a 1Password
    pausethescript "Sign in to 1Password, open its settings, go to the 'Developer' tab and check 'Integrate with 1Password CLI'. Then press 'Set up the SSH Agent': any choice in its dialogs is fine and there's nothing to copy, since the script restores your SSH config right after"
    restoreAppSettings ssh --overwrite
    op signin || stopOnFailure "The 1Password CLI sign-in"
fi

#
# Vim settings
#
# .vimrc and plugins from the Time Machine backup
#
restoreAppSettings vim

#
# Vundle
#
# Vim plugin manager
#
# https://github.com/VundleVim/Vundle.vim
#
# Notes: skipped when the vim restore already brought it back with the other plugins
#
if installFromGit git@github.com:VundleVim/Vundle.vim.git $HOME/.vim/bundle/Vundle.vim; then
    vim +PluginInstall +qall
fi

#
# mas-cli
#
# Unofficial macOS App Store CLI
#
# https://github.com/mas-cli/mas
#
# Notes: Need to install before Xcode
#
installkeg mas

#
# Xcode
#
# macOS/iOS Swift/Objective-C IDE
#
# https://developer.apple.com/xcode
#
# Notes: need to install before defbro
#
if installFromAppStore Xcode 497799835 --restore; then
    sudo /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -license accept
    sudo /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -runFirstLaunch
fi

#
# defbro
#
# CLI to change the default browser
#
# https://github.com/jwbargsten/defbro
#
installkeg jwbargsten/misc/defbro

#
# Duti
#
# Utility to set default applications for document types (file extensions)
#
# https://github.com/moretension/duti
#
installkeg duti

#
# jq
#
# Command-line JSON processor
#
# https://github.com/jqlang/jq
#
installkeg jq

#
# loginitems
#
# Utility to manage startup applications
#
# https://github.com/ojford/loginitems
#
installkeg ojford/formulae/loginitems

#
# sbedit
#
# Finder sidebar tool
#
# https://github.com/fabienconus/sidebar-editor
#
# Notes: not in Homebrew
#
if ! isCLAppInstalled sbedit; then
    downloadLatestRelease fabienconus/sidebar-editor sbedit.pkg
    installPKG sbedit.pkg
fi

#
# Node.js
#
# Node.js programming language SDK
#
# https://github.com/nodejs/node
#
# Notes: install before npm
#
installAsdfPlugin nodejs 26.15.0

#
# fileicon
#
# CLI to manage custom icons for files and folders
#
# https://github.com/mklement0/fileicon
#
installkeg fileicon

#
# Script Editor
#
giveAccessibilityPermission "Script Editor"

#
# terminal-notifier
#
# Utility to send macOS notifications
#
# https://github.com/julienXX/terminal-notifier
#
# Notes: Homebrew doesn't register the app with LaunchServices, so macOS blocks its notifications without asking
#
if installkeg terminal-notifier; then
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$(brew --prefix terminal-notifier)/terminal-notifier.app"
fi

#
# wallpaper
#
# Manage the wallpaper(s) from command line
#
# https://github.com/sindresorhus/macos-wallpaper
#
installkeg wallpaper

#
# fnt
#
# Font manager
#
# https://github.com/alexmyczko/fnt
#
if ! isCLAppInstalled fnt; then
    installkeg fnt
    fnt update
fi

########################
#                      #
# Applications Cleanup #
#                      #
########################

displaySection "Applications Cleanup"

removeApp GarageBand
removeApp iMovie
removeApp Keynote
removeApp Numbers
removeApp Pages

################
#              #
# Dock Cleanup #
#              #
################

displaySection "Dock Cleanup"

removeAppFromDock "App Store"
removeAppFromDock "Apps"
removeAppFromDock "Calendar"
removeAppFromDock "Contacts"
removeAppFromDock "FaceTime"
removeAppFromDock "Freeform"
removeAppFromDock "Games"
removeAppFromDock "iPhone Mirroring"
removeAppFromDock "Mail"
removeAppFromDock "Maps"
removeAppFromDock "Music"
removeAppFromDock "News"
removeAppFromDock "Notes"
removeAppFromDock "Phone"
removeAppFromDock "Reminders"
removeAppFromDock "Safari"
removeAppFromDock "System Settings"
removeAppFromDock "TV"

###########################
#                         #
# Top Helper Applications #
#                         #
###########################

displaySection "Top Helper Applications"

#
# Alfred
#
# Spotlight replacement
#
# https://www.alfredapp.com
#
if ! isAppInstalled Alfred; then
    installcask alfred --restore
    turnOffShortcut 64 "Spotlight's Cmd+Space shortcut, so Alfred can use it"
    defaults write com.runningwithcrayons.Alfred skipOnboardingV6 -bool true
    downloadFromiCloud Alfred
    giveAccessibilityPermission "Alfred 6"
    giveFullDiskAccessPermission "Alfred 6"
    open -a "Alfred 6"
    getLicense Alfred
    pausethescript "In Alfred preferences, go to General and set the Alfred Hotkey to Cmd+Space."
fi

#
# BetterCmdTab
#
# Tab manager
#
# https://github.com/rokartur/BetterCmdTab
#
installcask bettercmdtab --restore


#
# Brave Browser
#
# Chromium based browser
#
# https://github.com/brave
#
if ! isAppInstalled "Brave Browser"; then
    installcask brave-browser
    dockutil --add "/Applications/Brave Browser.app" --position 2 --allhomes
    defbro com.brave.Browser

    # Disable the browser print dialog
    defaults write com.brave.Browser DisablePrintPreview -bool true

    duti -s com.brave.Browser com.compuserve.gif all #GIF (Image)

    # Activate Brave Sync on main profile
    open -a "Brave Browser"
    pausethescript "In Brave, go to Settings > Get started and set the profile name to Fred. Then go to Settings > Sync, click 'Start using sync', then 'I have a Sync Code', and enter the code from a device in your main sync chain. Once joined, choose 'Sync everything' before continuing"

    # Activate Brave Sync on demo profile
    open -na "Brave Browser" --args --profile-directory=Demo
    pausethescript "In the new Brave window, go to Settings > Get started and set the profile name to Demo. Then go to Settings > Sync, click 'Start using sync', then 'I have a Sync Code', and enter the code from a device in your Demo sync chain. Once joined, choose 'Sync everything' before continuing"
fi

#
# Visual Studio Code
#
# Code editor
#
# https://github.com/microsoft/vscode
#
if ! isAppInstalled "Visual Studio Code"; then
    installcask visual-studio-code
    dockutil --add "/Applications/Visual Studio Code.app/" --allhomes
    code
    pausethescript "Click on the user icon, choose 'Backup and Sync Settings...' and Sign In using GitHub."

    npm config set editor code

    duti -s com.microsoft.VSCode public.css all #CSS
    duti -s com.microsoft.VSCode public.comma-separated-values-text all #CSV
    duti -s com.microsoft.VSCode com.netscape.javascript-source all #JavaScript
    duti -s com.microsoft.VSCode public.json all #JSON
    duti -s com.microsoft.VSCode dyn.ah62d4rv4ge8027pb all #lua
    duti -s com.microsoft.VSCode com.apple.log all #logs
    duti -s com.microsoft.VSCode net.daringfireball.markdown all #Markdown
    duti -s com.microsoft.VSCode public.php-script all #PHP
    duti -s com.microsoft.VSCode com.apple.property-list all # Plist
    duti -s com.microsoft.VSCode public.python-script all # Python
    duti -s com.microsoft.VSCode public.rtf all #RTF
    duti -s com.microsoft.VSCode public.ruby-script all #Ruby
    duti -s com.microsoft.VSCode dyn.ah62d4rv4ge81g3pdsmw1k62 all #Secrets (.env.secrets)
    duti -s com.microsoft.VSCode com.apple.terminal.shell-script all #SH
    duti -s com.microsoft.VSCode public.shell-script all #Shell script
    duti -s com.microsoft.VSCode public.svg-image all #SVG
    duti -s com.microsoft.VSCode dyn.ah62d4rv4ge81g6pq all #SQL
    duti -s com.microsoft.VSCode dyn.ah62d4rv4ge81k3u all #Terraform tf
    duti -s com.microsoft.VSCode dyn.ah62d4rv4ge81k3xxsvu1k3k all #Terraform tfstate
    duti -s com.microsoft.VSCode dyn.ah62d4rv4ge81k3x0qf3hg all #Terraform tfvars
    duti -s com.microsoft.VSCode public.plain-text all #TXT
    duti -s com.microsoft.VSCode public.mpeg-2-transport-stream all #TypeScript
    duti -s com.microsoft.VSCode public.xml all #XML
    duti -s com.microsoft.VSCode public.yaml all #YAML
    duti -s com.microsoft.VSCode public.zsh-script all #ZSH
fi

#
# CleanShot X
#
# Screenshot utility
#
# https://cleanshot.com
#
if ! isAppInstalled "CleanShot X"; then
    installcask cleanshot --restore
    giveAccessibilityPermission "CleanShot X"
    open -a "CleanShot X"
    getLicense "CleanShot X"
    pausethescript "Install the audio component for video audio recording before continuing. Go in Settings >> Recording >> Video and click on the 'Computer Audio Settings' button. In the new window, check the 'Record Computer Audio' checkbox, then click OK."
    pausethescript "You now need to configure the right keyboard shortcuts before continuing. Go in Settings >> Shortcuts. In the 'Screenshots' section, add 'CMD + Shift + 4' for 'Capture Area'. In the 'Screen Recording' section, add 'CMD + Shift + 6' for 'Record Screen / Stop Recording'. In the 'Scrolling Capture' section, add 'CMD + Shift + 5' for 'Scrolling Capture'. Finally, in the 'OCR' section, add 'CMD + Shift + 2' for 'Capture Text'. Remove other shortcuts. You can now close the window."
fi

#
# CommandQ
#
# Utility to prevent accidentally quitting an application
#
# https://commandqapp.com
#
if ! isAppInstalled CommandQ; then
    installcask commandq
    open -a CommandQ
    addLoginItem CommandQ
    getLicense CommandQ
fi

#
# Espanso
#
# Text expander / snippet
#
# https://github.com/espanso/espanso
#
# Notes: if there is any error when loading it with the settings, check https://github.com/espanso/espanso/issues/1059
#
if installcask espanso --restore; then
    giveAccessibilityPermission Espanso
    open -a Espanso
    pausethescript "Complete the Espanso wizard and close the second one it opens before continuing"
fi

#
# HSTR
#
# Shell command history management
#
# https://github.com/dvorka/hstr
#
installkeg hstr

#
# Karabiner-Elements
#
# Keyboard customization utility
#
# https://github.com/pqrs-org/Karabiner-Elements
#
if installcask karabiner-elements --restore; then
    pausethescript "Complete the Setup list in the Karabiner-Elements Settings window before continuing"
fi

#
# KeepingYouAwake
#
# Menubar app to manage caffeinate
#
# https://github.com/newmarcel/KeepingYouAwake
#
if installcask keepingyouawake --restore; then
    open -a KeepingYouAwake
    addLoginItem KeepingYouAwake
fi

#
# MeetingBar
#
# Calendar menubar app
#
# https://github.com/leits/MeetingBar
#
if installcask meetingbar --restore; then
    open -a MeetingBar
    pausethescript "Allow MeetingBar's notifications, then click its menubar icon, choose 'Reconnect Google Calendar' and sign in before continuing"
    addLoginItem MeetingBar
fi

#
# Mic Drop
#
# Easily mute or unmute your microphone
#
# https://getmicdrop.com
#
# Notes: Homebrew version is not updated
#
if installFromAppStore "Mic Drop" 1489816366 --restore=micdrop; then
    open -a "Mic Drop"
    addLoginItem "Mic Drop"
fi

#
# Rectangle
#
# Window manager
#
# https://github.com/rxhanson/Rectangle
#
if installcask rectangle --restore; then
    giveAccessibilityPermission Rectangle
    open -a Rectangle
fi

#
# Slack
#
# Text-based communication app
#
# https://slack.com
#
if ! isAppInstalled Slack; then
    installcask slack
    dockutil --add /Applications/Slack.app/ --allhomes
    open -a Slack
    local slack_workspaces=($(read1Password item list --categories Login --format json | jq '.[] | select(.title|test("Slack")) | .urls[0].href' | tr -d '"'))
    for slack in "${slack_workspaces[@]}"; do
      open "$slack"
      pausethescript "Sign in this Slack community: $slack"
    done
    pausethescript "Do CMD + Shift + S in Slack to show all workspaces permanently on the sidebar"
fi

#
# The Clock
#
# macOS Clock replacement with more advance features like work clocks & time zones
#
# https://www.seense.com/the_clock/
#
# Notes
# - You cannot remove the clock from the menubar anymore: minimizing used space as analog
#
if ! isAppInstalled "The Clock"; then
    defaults write com.apple.menuextra.clock IsAnalog -bool true
    installcask the-clock
    open -a "The Clock"
    addLoginItem "The Clock"
    getLicense "The Clock"
    pausethescript "Before continuing, restore the settings of The Clock by going in 'Settings' and select the tab 'Backup/Restore'. Click on the 'iCloud' checkbox, and click the 'Restore' button."
fi

#
# Zoom
#
# Video conference
#
# https://zoom.us
#
if ! isAppInstalled "zoom.us"; then
    installcask zoom
    giveScreenRecordingPermission zoom.us
    open "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=us.zoom.xos"
    pausethescript "Turn on Allow notifications for Zoom in System Settings before continuing"
fi


##################################
#                                #
# Dock & Menu Bar Configurations #
#                                #
##################################

displaySection "Dock & Menu Bar Configurations"

#
# Click wallpaper to reveal desktop
#
defaults write com.apple.WindowManager EnableStandardClickToShowDesktop -bool false

#
# Minimize windows into application icon
#
defaults write com.apple.dock minimize-to-application -bool true

#
# Position on screen
#
defaults write com.apple.dock "orientation" -string "right"

#
# Show suggested and recent apps in Dock
#
defaults write com.apple.dock show-recents -bool false

#
# Tile Size
#
defaults write com.apple.dock tilesize -int 35


#########################
#                       #
# Finder Configurations #
#                       #
#########################

displaySection "Finder Configurations"

#
# .DS_Store files creation on Network Disk
#
defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true

#
# Disable actions images
#
defaults write -g NSMenuEnableActionImages -bool false

#
# Extension Change Warning
#
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false

#
# Show Library Folder
#
sudo chflags nohidden $HOME/Library

#
# Settings - General - New Finder windows show
#
defaults write com.apple.finder NewWindowTarget -string "PfLo"
defaults write com.apple.finder NewWindowTargetPath -string "file://${HOME}/Downloads"

#
# Settings - Advanced - Show all filename extensions
#
defaults write -g AppleShowAllExtensions -bool true

#
# View - Show Path Bar
#
defaults write com.apple.finder ShowPathbar -bool true

#
# View - Show Status Bar
#
defaults write com.apple.finder ShowStatusBar -bool true

#
# Settings - General - Show these items on the desktop - CDs, DVDs, and iPods
#
defaults write com.apple.finder ShowRemovableMediaOnDesktop -bool false

#
# Settings - General - Show these items on the desktop - External disks
#
defaults write com.apple.finder ShowExternalHardDrivesOnDesktop -bool false

#
# Settings - Sidebar - Show these items in the sidebar
#
defaults write com.apple.Finder ShowRecentTags -bool false

#
# Default Search Scope: search the current folder by default
#
defaults write com.apple.finder FXDefaultSearchScope -string "SCcf"

#
# Expand Save Panel by default
#
defaults write NSGlobalDomain NSNavPanelExpandedStateForSaveMode -bool true

#
# Show all hidden files
#
defaults write com.apple.finder AppleShowAllFiles -bool true

#
# Sidebar Favorites Reordering
#
setFinderSidebarFavorites "$HOME/Downloads" "$HOME/Documents" /Applications


###########################
#                         #
# Keyboard Configurations #
#                         #
###########################

displaySection "Keyboard Configurations"

#
# Accent characters menu on press & hold a letter with possible accents
#
defaults write -g ApplePressAndHoldEnabled -bool true

#
# Add period with double-space
#
defaults write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false

# Press Fn to (do nothing)
defaults write com.apple.HIToolbox AppleFnUsageType -bool false


##################################
#                                #
# Mission Control Configurations #
#                                #
##################################

displaySection "Mission Control Configurations"

#
# Hot Corners - Bottom Right (disable Note app)
#
defaults write com.apple.dock wvous-br-corner -int 0

################################
#                              #
# Notifications Configurations #
#                              #
################################

#
# Allow notifications from iPhone - Allow Live Activities from iPhone
#
defaults write com.apple.controlcenter RemoteLiveActivitiesEnabled -bool false

#####################################
#                                   #
# Security & Privacy Configurations #
#                                   #
#####################################

displaySection "Security & Privacy Configurations"

#
# General - Allow apps downloaded from Anywhere
#
sudo spctl --master-disable

#
# Network - Firewall
#
sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on

###########################
#                         #
# Sharing  Configurations #
#                         #
###########################

displaySection "Sharing  Configurations"

#
# Computer name
#
sudo scutil --set ComputerName "lapta"
sudo scutil --set HostName "lapta"
sudo scutil --set LocalHostName "lapta"
sudo defaults write /Library/Preferences/SystemConfiguration/com.apple.smb.server NetBIOSName -string "lapta"


########################
#                      #
# Sound Configurations #
#                      #
########################

displaySection "Sound Configurations"

#
# Sound Effects - Play sound on startup
#
sudo nvram StartupMute=%01

#
# Sound Effects - Play user interface sound effects
#
defaults write com.apple.sound.uiaudio.enabled -bool false


###########################
#                         #
# Trackpad Configurations #
#                         #
###########################

displaySection "Trackpad Configurations"

#
# More Gestures - App Exposé
#
defaults write com.apple.AppleMultitouchTrackpad TrackpadFourFingerVertSwipeGesture -bool false

#
# More Gestures - Launchpad
#
defaults write com.apple.AppleMultitouchTrackpad TrackpadFourFingerPinchGesture -bool false

#
# More Gestures - Mission Control
#
defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerVertSwipeGesture -bool false

#
# More Gestures - Notification Center
#
defaults write com.apple.AppleMultitouchTrackpad TrackpadTwoFingerFromRightEdgeSwipeGesture -bool false

#
# More Gestures - Show Desktop
#
defaults write com.apple.AppleMultitouchTrackpad TrackpadFiveFingerPinchGesture -bool false

#
# Point & Click - Look up & data detector
#
defaults write NSGlobalDomain com.apple.trackpad.forceClick -bool false

# Point & Click - Silent clicking (not in the settings page anymore)
defaults write com.apple.AppleMultitouchTrackpad ActuationStrength -int 0


################################
#                              #
# User & Groups Configurations #
#                              #
################################

displaySection "User & Groups Configurations"

#
# Guest User
#
sudo defaults write /Library/Preferences/com.apple.AppleFileServer guestAccess -bool false
sudo defaults write /Library/Preferences/SystemConfiguration/com.apple.smb.server AllowGuestAccess -bool false


#######################
#                     #
# Misc Configurations #
#                     #
#######################

displaySection "Misc Configurations"

#
# Input source switch popup
#
# Notes: This is the keyboard layout blue icons that is sometimes shown by macOS on application text input.
#
defaults write kCFPreferencesAnyApplication TSMLanguageIndicatorEnabled 0

#
# Internet Accounts: fred.dev
#
if ! isInternetAccountExists "fred.dev"; then
    open /System/Library/PreferencePanes/InternetAccounts.prefPane
    pausethescript "Add your fred.dev account to the macOS Internet Accounts"
else
    echo $fg[green]"Skipped $fg[blue]fred.dev$fg[green] internet account configuration as it already exists"$reset_color
fi

#
# Internet Accounts: Tiugo
#
if ! isInternetAccountExists "Tiugo"; then
    open /System/Library/PreferencePanes/InternetAccounts.prefPane
    pausethescript "Add your Tiugo account to the macOS Internet Accounts"
else
    echo $fg[green]"Skipped $fg[blue]Tiugo$fg[green] internet account configuration as it already exists"$reset_color
fi

#
# Locate database generation
#
if [[ ! -f /var/db/locate.database ]]; then
 sudo launchctl load -w /System/Library/LaunchDaemons/com.apple.locate.plist
fi

#
# Printer
#
local alreadyInstalled=$(system_profiler SPPrintersDataType | grep "The printers list is empty")
if [[ -n "$alreadyInstalled" ]]; then
    open /System/Library/PreferencePanes/PrintAndScan.prefPane
    pausethescript "Add your HP OfficeJet 7740"
fi

#
# Quartz filters
#
# Custom PDF filters for Preview and ColorSync
#
restoreAppSettings quartz-filters

#
# SMB
#
# Use Ethernet over Wi-Fi for network shares when both are connected (SMB Multichannel)
#
if ! grep -qx "mc_prefer_wired=yes" /etc/nsmb.conf 2>/dev/null; then
    echo $fg[blue]"Starting the SMB configuration to prefer Ethernet over Wi-Fi"$reset_color
    printf '[default]\nmc_prefer_wired=yes\n' | sudo tee -a /etc/nsmb.conf > /dev/null
else
    echo $fg[green]"Skipped $fg[blue]SMB Ethernet preference$fg[green] as it's already configured"$reset_color
fi

#
# Time Machine
#
if [[ $(tmutil destinationinfo &>/dev/null) ]]; then
    sudo tmutil setdestination -p "smb://fharper@synology.local/Time Machine Backup/"
fi

excludeFromTimeMachine "Android emulators" "/Users/fharper/.android/avd"
excludeFromTimeMachine "Android SDK" "/Users/fharper/Library/Android/sdk"
excludeFromTimeMachine "asdf runtimes" "/Users/fharper/.asdf/installs"
excludeFromTimeMachine "Brave web cache" "/Users/fharper/Library/Application Support/BraveSoftware/Brave-Browser/Default/Service Worker/CacheStorage"
excludeFromTimeMachine "Bun cache" "/Users/fharper/.bun/install/cache"
excludeFromTimeMachine "Discord cache" "/Users/fharper/Library/Application Support/discord/Cache"
excludeFromTimeMachine "Discord code cache" "/Users/fharper/Library/Application Support/discord/Code Cache"
excludeFromTimeMachine "Gradle cache" "/Users/fharper/.gradle/caches"
excludeFromTimeMachine "Gradle wrappers" "/Users/fharper/.gradle/wrapper"
excludeFromTimeMachine "LM Studio runtimes" "/Users/fharper/.lmstudio/extensions"
excludeFromTimeMachine "Notion cache" "/Users/fharper/Library/Application Support/Notion/Partitions/notion/Cache"
excludeFromTimeMachine "Notion web cache" "/Users/fharper/Library/Application Support/Notion/Partitions/notion/Service Worker/CacheStorage"
excludeFromTimeMachine "npm cache" "/Users/fharper/.npm"
excludeFromTimeMachine "NuGet packages" "/Users/fharper/.nuget/packages"
excludeFromTimeMachine "Ollama models" "/Users/fharper/.ollama/models"
excludeFromTimeMachine "Slack web cache" "/Users/fharper/Library/Application Support/Slack/Service Worker/CacheStorage"
excludeFromTimeMachine "Spotify cache" "/Users/fharper/Library/Application Support/Spotify/PersistentCache"
excludeFromTimeMachine "Todoist cache" "/Users/fharper/Library/Application Support/Todoist/Cache"
excludeFromTimeMachine "Todoist code cache" "/Users/fharper/Library/Application Support/Todoist/Code Cache"
excludeFromTimeMachine "Todoist web cache" "/Users/fharper/Library/Application Support/Todoist/Service Worker/CacheStorage"
excludeFromTimeMachine "user cache folder" "/Users/fharper/.cache"
excludeFromTimeMachine "VS Code cache" "/Users/fharper/Library/Application Support/Code/Cache"
excludeFromTimeMachine "VS Code cached data" "/Users/fharper/Library/Application Support/Code/CachedData"
excludeFromTimeMachine "VS Code cached extensions" "/Users/fharper/Library/Application Support/Code/CachedExtensionVSIXs"
excludeFromTimeMachine "VS Code logs" "/Users/fharper/Library/Application Support/Code/logs"
excludeFromTimeMachine "Xcode build cache" "/Users/fharper/Library/Developer/Xcode/DerivedData"
excludeFromTimeMachine "Yarn cache" "/Users/fharper/.yarn/berry/cache"

#
# Wallpaper
#
wallpaper set /Users/fharper/Documents/misc/background.png


########################
#                      #
# Apply Configurations #
#                      #
########################

echo $fg[blue]"The Dock, Finder & SystemUIServer will restart, giving a flashing impression: it's normal\n"$reset_color
killall Finder
killall Dock
killall SystemUIServer


#####################
#                   #
# Main applications #
#                   #
#####################

displaySection "Main applications"

#
# Antidote
#
# English & French corrector & dictionary
#
# https://www.antidote.info
#
if ! isAppInstalled Antidote; then
    open https://services.druide.com/
    pausethescript "Download Antidote in the macsetup folder before continuing"
    cd $HOME/Downloads/
    local filename=$(findfilewithregex "Antidote")
    installPKGfromDMG "$filename"
    cd -
    dockutil --add "/Applications/Antidote/Antidote 11.app/"
    addLoginItem Antidote
    open -a "Connectix 11.app"
fi

#
# AppCleaner
#
# Applications uninstaller
#
# https://freemacsoft.net/appcleaner
#
if installcask appcleaner --restore; then
    giveFullDiskAccessPermission "AppCleaner"
fi

#
# Home Assistant
#
# Home automation
#
# https://github.com/home-assistant/iOS
#
if ! isAppInstalled "Home Assistant"; then
    installcask home-assistant
    dockutil --add /Applications/Home Assistant.app/ --allhomes
fi

#
# MeetingAudio
#
# Menubar app that switches the sound output to a meeting device
#
# https://github.com/fharper/meeting-audio
#
if installcask fharper/tap/meeting-audio MeetingAudio; then
    open -a MeetingAudio
    pausethescript "pick the meeting output in the MeetingAudio menu and check Open at Login before continuing"
fi

#
# Mumu X
#
# Emoji picker
#
# https://getmumu.com
#
if ! isAppInstalled "Mumu X"; then
    installcask mumu-x
    addLoginItem "Mumu X"
    giveAccessibilityPermission "Mumu X"
fi

#
# Notion
#
# Notes application
#
# https://www.notion.so
#
if ! isAppInstalled Notion; then
    installcask notion
    dockutil --add "/Applications/Notion.app" --allhomes
fi

#
# OpenInEditor-Lite
#
# Finder Toolbar app to open the current directory in your preferred Editor
#
# https://github.com/Ji4n1ng/OpenInTerminal
#
if ! isAppInstalled OpenInEditor-Lite; then
    installcask openineditor-lite
    defaults write wang.jianing.app.OpenInEditor-Lite LiteDefaultEditor "Visual Studio Code"
    open /Applications
    pausethescript "drag openinterminal-lite in Finder toolbar while pressing Command before continuing"

    # Set proper icon
    downloadZip Ji4n1ng/OpenInTerminal --having-asset Icons.zip --filter Icons.zip
    fileicon set /Applications/OpenInEditor-Lite.app icons/icon_vscode_dark.icns
    rm -rf icons
fi

#
# OpenInTerminal-Lite
#
# Finder Toolbar app to open the current directory in your preferred Terminal
#
# https://github.com/Ji4n1ng/OpenInTerminal
#
if ! isAppInstalled OpenInTerminal-Lite; then
    installcask openinterminal-lite
    defaults write wang.jianing.app.OpenInTerminal-Lite LiteDefaultTerminal Ghostty
    open /Applications
    pausethescript "drag openinterminal-lite in Finder toolbar while pressing Command before continuing"

    # Set proper icon
    downloadZip Ji4n1ng/OpenInTerminal --having-asset Icons.zip --filter Icons.zip
    fileicon set /Applications/OpenInTerminal-Lite.app icons/icon_terminal_dark.icns
    rm -rf icons
fi

#
# Preview Closer
#
# Menubar app that quits Preview once its last document is closed
#
# https://github.com/fharper/preview-closer
#
if installcask fharper/tap/preview-closer "Preview Closer"; then
    open -a "Preview Closer"
fi

#
# QR to Clipboard
#
# One-shot app that copies the QR codes on screen to the clipboard
#
# https://github.com/fharper/qr-to-clipboard
#
if installcask fharper/tap/qr-to-clipboard "QR to Clipboard"; then
    giveScreenRecordingPermission "QR to Clipboard"
fi

#
# Rain
#
# Simple macOS menubar app that play rainforest sound
#
# https://github.com/fharper/rain
#
if installcask fharper/tap/rain rain; then
    addLoginItem Rain
fi

#
# rmtrash
#
# rm replacement that moves files to the Trash folder
#
# https://github.com/TBXark/rmtrash
#
installkeg rmtrash

#
# Spotify
#
# Music service player
#
# https://www.spotify.com
#
if ! isAppInstalled Spotify; then
    installcask spotify
    dockutil --add /Applications/Spotify.app --allhomes
fi

#
# Thunderbird
#
# Mail client
#
# https://thunderbird.net
#
if ! isAppInstalled Thunderbird; then
    installcask thunderbird
    dockutil --add /Applications/Thunderbird.app/ --allhomes
    pausethescript "Move the Thunderbird folder from the user library folder from the previous computer to this one"

    # Will work once the computer is rebooted
    defaults write com.apple.LaunchServices/com.apple.launchservices.secure LSHandlers -array-add '{LSHandlerURLScheme=mailto;LSHandlerRoleAll=org.mozilla.thunderbird;}'
fi

#
# Todoist
#
# Todo app
#
# https://todoist.com
#
if ! isAppInstalled Todoist; then
    installcask todoist
    dockutil --add /Applications/Todoist.app --allhomes
    addLoginItem Todoist
fi


###################
#                 #
# Developer stuff #
#                 #
###################

displaySection "Developer stuff"

#
# .NET Core
#
# .NET Core Programming Language
#
# https://github.com/dotnet/core
#
if [[ ! $(asdf current dotnet-core) ]]; then
    installAsdfPlugin dotnet-core 10.0.100
    dotnet dev-certs https --trust
fi

#
# Act
#
# Run your GitHub Actions locally
#
# https://github.com/nektos/act
#
installkeg act

#
# actionlint
#
# Static checker for GitHub Actions workflow files
#
# https://github.com/rhysd/actionlint
#
installkeg actionlint

#
# Air
#
# Live reload for Go applications
#
# https://github.com/cosmtrek/air
#
installGoApp github.com/air-verse/air latest

#
# ajv-cli
#
# Ajv JSON Schema Validator CLI
#
# https://github.com/ajv-validator/ajv-cli
#
installNodePackages ajv-cli

#
# Akamai Linode
#
# Linode CLI
#
# https://github.com/linode/linode-cli
#
if ! isCLAppInstalled linode; then
    installkeg linode-cli
    confirm "Do you want to configure the Akamai Linode CLI now?" "linode configure"
fi

#
# Android Studio
#
# Android development environment
#
# https://developer.android.com/studio
#
installcask android-studio

#
# Angular
#
# JavaScript framework
#
# https://github.com/angular/angular
#
installkeg angular-cli

#
# argo
#
# Argo Workflows CLI
#
# https://github.com/argoproj/argo-workflows/
#
installkeg argo

#
# argocd
#
# Argo CD CLI
#
# https://github.com/argoproj/argo-cd
#
installkeg argocd

#
# aws-cli
#
# Amazon Web Services CLI
#
# https://github.com/aws/aws-cli
#
if ! isCLAppInstalled aws; then
    installkeg awscli

    confirm "Do you want to configure the AWS CLI now?" "aws configure"
fi

#
# BFG Repo-Cleaner
#
# git-filter-branch replacement
#
# https://github.com/rtyley/bfg-repo-cleaner
#
installkeg bfg

#
# Black
#
# Python code formatter
#
# https://github.com/psf/black
#
installkeg black

#
# Bun
#
# JavaScript all-in-one toolkit
#
# https://bun.com
#
installkeg bun

#
# cabal-install
#
# Build & installation tool for Haskell application
#
# https://github.com/haskell/cabal
#
installkeg cabal-install

#
# Caddy
#
# HTTP server
#
# https://github.com/caddyserver/caddy
#
installkeg caddy

#
# caniuse-cmd
#
# Search caniuse.com from the command line
#
# https://github.com/sgentle/caniuse-cmd
#
installNodePackages caniuse-cmd

#
# ccusage
#
# Analyze coding (agent) CLI token usage and costs from local data
#
# https://github.com/ryoppippi/ccusage
#
installkeg ccusage

#
# Charles Proxy
#
# HTTP proxy, monitor & reverse proxy
#
# https://www.charlesproxy.com
#
installcask charles

#
# Chrome Webstore CLI
#
# CLI for interacting with Google Chrome Webstore
#
# https://github.com/vladimyr/chrome-webstore-cli
#
installNodePackages chrome-webstore-cli

#
# Civo
#
# Civo CLI
#
# https://github.com/civo/cli
#
installkeg civo/tools/civo

#
# claude-afterlife
#
# Reopen Claude Code sessions lost to a reboot or a terminal quitting
#
# https://github.com/balintb/claude-afterlife
#
if ! isCLAppInstalled claude-afterlife; then
    installkeg balintb/tap/claude-afterlife
    claude-afterlife install
fi

#
# Claude Code
#
# AI-powered coding assistant
#
# https://claude.ai
#
installcask claude-code

#
# cockroach-sql
#
# CockroachDB CLI
#
# https://www.cockroachlabs.com
#
installkeg cockroachdb/tap/cockroach-sql

#
# CocoaPods
#
# XCode dependency manager
#
# https://github.com/CocoaPods/CocoaPods
#
installkeg cocoapods

#
# commitlint
#
# Lint commit messages
#
# https://github.com/conventional-changelog/commitlint
#
installkeg commitlint

#
# composer
#
# PHP Dependency Manager
#
# https://github.com/composer/composer
#
installkeg composer

#
# Cordova CLI
#
# CLI for Cordova
#
# https://github.com/apache/cordova-cli
#
installNodePackages cordova

#
# Curl
#
# Transfer data from URL CLI
#
# https://github.com/curl/curl
#
installkeg curl

#
# delete-gh-workflow-runs
#
# Easily mass-delete GitHub Workflow runs
#
# https://github.com/jv-k/delete-gh-workflow-runs
#
installNodePackages delete-workflow-runs

#
# Delve
#
# Go Debugger
#
# https://github.com/go-delve/delve
#
installkeg delve

#
# DB Browser for SQLite
#
# SQLite database browser GUI
#
# https://github.com/sqlitebrowser/sqlitebrowser
#
installcask db-browser-for-sqlite "DB Browser for SQLite"

#
# Deno
#
# deno programming language (runtime)
#
# https://github.com/denoland/deno
#
installAsdfPlugin deno 2.4.2

#
# direnv
#
# Load and unload environment variables depending on the current directory
#
# https://github.com/direnv/direnv
#
installkeg direnv

#
# dive
#
# A tool for exploring each layer of Docker images
#
# https://github.com/wagoodman/dive
#
installkeg dive

#
# Docker Desktop
#
# Virtualization tool
#
# https://www.docker.com
#
installcask docker

#
# doctl
#
# DigitalOcean CLI
#
# https://github.com/digitalocean/doctl
#
if ! isCLAppInstalled doctl; then
    installkeg doctl
    doctl auth init
    #copy CLI token from 1p before auth
fi

#
# ESLint
#
# JavaScript linter
#
# https://github.com/eslint/eslint
#
# Notes: before the other ESLint plugins and formatters
#
installkeg eslint

#
# ESLint Formatter Pretty
#
# Pretty ESLint formatter
#
# https://github.com/sindresorhus/eslint-formatter-pretty
#
installNodePackages eslint-formatter-pretty

#
# eslint-plugin-markdown
#
# Lint JavaScript code blocks in Markdown documents
#
# https://github.com/eslint/eslint-plugin-markdown
#
installNodePackages eslint-plugin-markdown

#
# eslint-plugin-react
#
# React-specific linting rules for ESLint
#
# https://github.com/yannickcr/eslint-plugin-react
#
installNodePackages eslint-plugin-react

#
# eslint-plugin-ui-testing
#
# ESLint plugin that helps following best practices when writing UI tests like with Puppeteer
#
# https://github.com/kwoding/eslint-plugin-ui-testing
#
# Notes: needed for Puppeteer
#
installNodePackages eslint-plugin-ui-testing

#
# eslint-plugin-jest
#
# ESLint plugin for Jest
#
# https://github.com/jest-community/eslint-plugin-jest
#
installNodePackages eslint-plugin-jest

#
# eslint-plugin-security-node
#
# ESLint security plugin for Node.js
#
# https://github.com/gkouziik/eslint-plugin-security-node
#
installNodePackages eslint-plugin-security-node

#
# eslint-plugin-jsx-a11y
#
# a11y rules on JSX elements
#
# https://github.com/jsx-eslint/eslint-plugin-jsx-a11y
#
installNodePackages eslint-plugin-jsx-a11y

#
# eslint-plugin-i18n
#
# ESLint rules to find out the texts and messages not internationalized in the project
#
# https://github.com/chejen/eslint-plugin-i18n
#
installNodePackages eslint-plugin-i18n

#
# eslint-plugin-jsdoc
#
# JSDoc specific linting rules for ESLint
#
# https://github.com/gajus/eslint-plugin-jsdoc
#
installNodePackages eslint-plugin-jsdoc

#
# eslint-plugin-json
#
# JSON files rules
#
# https://github.com/azeemba/eslint-plugin-json
#
installNodePackages eslint-plugin-json

#
# eslint-mdx
#
# ESLint Parser/Plugin for MDX
#
# https://github.com/mdx-js/eslint-mdx
#
installNodePackages eslint-plugin-mdx

#
# Expo CLI
#
# Tools for creating, running, and deploying Universal Expo & React Native apps
#
# https://github.com/expo/expo-cli
#
installNodePackages expo-cli

#
# flow-bin
#
# Binary wrapper for Flow - A static type checker for JavaScript
#
# https://github.com/flow/flow-bin
#
# Notes:
#  - Needed by the vscode-flow-ide Visual Studio Code extension
#
installNodePackages flow-bin

#
# Gist
#
# CLI to manage gist
#
# https://github.com/defunkt/gist
#
if ! isCLAppInstalled gist; then
    installkeg gist
    gist --login
fi

#
# Git Branch Status
#
# Prints git branch sync status reports
#
# https://github.com/bill-auger/git-branch-status
#
installNodePackages git-branch-status

#
# Git Open
#
# Open the GitHub page for a repository
#
# https://github.com/paulirish/git-open
#
# Notes:
#  - git-open in Homebrew isn't the same
#
installNodePackages git-open

#
# Git Recent
#
# See your latest local git branches, formatted real fancy
#
# https://github.com/paulirish/git-recent
#
installkeg git-recent

#
# Git Sizer
#
# Compute various size metrics for a Git repository
#
# https://github.com/github/git-sizer
#
installkeg git-sizer

#
# GitHub CLI
#
# GitHub CLI
#
# https://github.com/cli/cli
#
if ! isCLAppInstalled gh; then
    installkeg gh
    gh auth login
    gh config set editor "code --wait"
    gh config set telemetry disabled
fi

#
# GitLab CLI
#
# GitLab CLI
#
# https://gitlab.com/gitlab-org/cli
#
if ! isCLAppInstalled glab; then
    installkeg glab

    if [[ -z "${GITLAB_TOKEN}" ]]; then
        glab auth login
    fi
fi

#
# Gitleaks
#
# Detect hardcoded secrets
#
# https://github.com/gitleaks/gitleaks
#
installkeg gitleaks

#
# GNU sed
#
# GNU implementation of the famous sed
#
# https://www.gnu.org/software/sed/
#
installkeg gnu-sed

#
# go-jira
#
# CLI for Jira
#
# https://github.com/go-jira/jira
#
if ! isCLAppInstalled jira; then
    installkeg go-jira

    confirm "Do you want to connect the JIRA CLI right now?" "jira session"
fi

#
# golangci-lint
#
# Go linter
#
# https://github.com/golangci/golangci-lint
#
installkeg golangci-lint

#
# Google Cloud SDK
#
# Google Cloud CLI
#
# https://cloud.google.com/sdk
#
if ! isCLAppInstalled gcloud; then
    installcask google-cloud-sdk
    gcloud config set disable_usage_reporting true
    gcloud components install gke-gcloud-auth-plugin

    # Configure gcloud
    local confirmation=$(gum confirm "Do you want to log into Google Cloud right now?" && echo "true" || echo "false")
    if [[ $confirmation == "true" ]] ; then
        gcloud auth login
        gcloud config set compute/region us-east1
        gcloud config set compute/zone us-east1-b
    fi
fi

#
# gopls
#
# Go language server
#
# https://github.com/golang/tools/tree/master/gopls
#
# Notes:
#  - Needed by the Go extension for Visual Studio Code
#
installkeg gopls

#
# GPG Suite
#
# GPG keychain management & tools
#
# https://gpgtools.org
#
if ! isAppInstalled "GPG Keychain"; then
    installcask gpg-suite
    read1Password document get "PGP/GPG Key" | gpg --import
    pausethescript "Enter your passphrase to finish the import of your private PGP key before continuing"
fi

#
# Grip
#
# GitHub Readme Instant Preview
#
# https://github.com/joeyespo/grip
#
installkeg grip

#
# gulp-cli
#
# Gulp CLI
#
# https://github.com/gulpjs/gulp-cli
#
installkeg gulp-cli

#
# Hadolint
#
# Docker file linter
#
# https://github.com/hadolint/hadolint
#
installkeg hadolint

#
# Helm
#
# Kubernetes Package Manager
#
# https://github.com/helm/helm
#
if ! isCLAppInstalled helm; then
    installkeg helm

    helm repo add argo https://argoproj.github.io/argo-helm
    helm repo add bitnami https://charts.bitnami.com/bitnami
    helm repo add chaoskube https://linki.github.io/chaoskube/
    helm repo add grafana https://grafana.github.io/helm-charts
    helm repo add kubeinvaders https://lucky-sideburn.github.io/helm-charts/
    helm repo add kubernetes-dashboard https://kubernetes.github.io/dashboard/
    helm repo add kubescape https://kubescape.github.io/helm-charts/
    helm repo add opencost https://opencost.github.io/opencost-helm-chart/
    helm repo add portainer https://portainer.github.io/k8s
    helm repo add robusta https://robusta-charts.storage.googleapis.com
    helm repo add yourls https://charts.yourls.org

    helm repo update
fi

#
# http-server
#
# HTTP server
#
# https://github.com/http-party/http-server
#
# Notes: I prefer to use caddy, but needed for TinyMCE blog articles
#
installkeg http-server

#
# Hukum
#
# Displays Github Action live progress in the terminal
#
# https://github.com/abskmj/hukum
#
installNodePackages hukum

#
# ImageMagick
#
# Images tooling suite
#
# https://github.com/ImageMagick/ImageMagick
#
# Notes:
#  - Needed before PHP install with asdf
#
installkeg imagemagick

#
# iOS Deploy
#
# Install and debug iPhone apps from the command line, without using Xcode
#
# https://github.com/ios-control/ios-deploy
#
installkeg ios-deploy

#
# Java (OpenJDK)
#
# Java programming language
#
# https://openjdk.org
#
installAsdfPlugin java openjdk-24.0.2

#
# Jest
#
# JavaScript Testing Framework
#
# https://github.com/facebook/jest
#
installNodePackages jest

#
# json2csv
#
# JSON to CSV converting tool
#
# https://github.com/zemirco/json2csv
#
installNodePackages json2csv

#
# Jsonnet
#
# JSON extension for data templating
#
# https://github.com/google/jsonnet
#
installkeg jsonnet

#
# JupyterLab
#
# Jupyter notebooks IDE
#
# https://jupyter.org/

installcask jupyterlab

#
# k3d
#
# k3s multi-nodes tools for Docker
#
# https://github.com/k3d-io/k3d
#
installkeg k3d

#
# K9s
#
# Kubernetes cluster management from the CLI
#
# https://github.com/derailed/k9s
#
installkeg k9s

#
# Korb
#
# Move Kubernetes PVCs between Storage Classes and Namespaces (or export their content)
#
# https://github.com/BeryJu/korb
#
installkeg krob

#
# Krew
#
# kubectl plugins manager
#
# https://github.com/kubernetes-sigs/krew
#
installkeg krew

#
# KubeColor
#
# Colorize your kubectl output
#
# https://github.com/kubecolor/kubecolor
#
installkeg kubecolor

#
# kubectl
#
# Kubernetes CLI
#
# https://github.com/kubernetes/kubectl
#
if ! isCLAppInstalled kubectl; then
    installkeg kubectl
    kubectl krew update
fi

#
# kubectx & kubens
#
# Kubernetes clusters & namespaces switcher
#
# https://github.com/ahmetb/kubectx
#
installkeg kubectx

#
# Kubescape
#
# Kubernetes security audit tool
#
# https://github.com/kubescape/kubescape
#
installkeg kubescape

#
# kustomize
#
# Customize Kubernetes YAML configurations files
#
# https://github.com/kubernetes-sigs/kustomize
#
installkeg kustomize

#
# Less
#
# Dynamic stylesheet language
#
# https://github.com/less/less.js
#
installNodePackages less

#
# Lighthouse
#
# Analyzes web pages for performance & best practices
#
# https://github.com/GoogleChrome/lighthouse
#
installNodePackages lighthouse

#
# localtunnel
#
# Expose localhost to the web
#
# https://github.com/localtunnel/localtunnel
#
installkeg localtunnel

#
# lsof
#
# List open files
#
# https://github.com/lsof-org/lsof
#
# Notes: newer version than the macOS default one
#
installkeg lsof

#
# Lynis
#
# Security auditing tool for Linux, macOS, and UNIX-based systems
#
# https://github.com/CISOfy/lynis
#
installkeg lynis

#
# MAC Address Vendor Lookup
#
# Command line tool for macaddress.io API
#
# https://github.com/CodeLineFi/maclookup-cli
#
installPythonApp maclookup-cli

#
# markdown-link-check
#
# Check links inside Markdown files
#
# https://github.com/tcort/markdown-link-check
#
installNodePackages markdown-link-check

#
# markdownlint-cli2
#
# Markdown linting CLI
#
# https://github.com/DavidAnson/markdownlint-cli2
#
installkeg markdownlint-cli2

#
# Microsoft Azure
#
# Azure CLI
#
# https://github.com/Azure/azure-cli
#
installcask azure-cli

#
# Mocha
#
# Node.js testing framework
#
# https://github.com/mochajs/mocha
installNodePackages mocha

#
# minikube
#
# Run Kubernetes locally
#
# https://github.com/kubernetes/minikube
#
installkeg minikube

#
# mkcert
#
# Tool to make local trusted development certificates
#
# https://github.com/FiloSottile/mkcert
#
if ! isCLAppInstalled mkcert; then
    installkeg mkcert
    mkcert -install
fi

# mongosh
#
# MongoDB Shell
#
# https://github.com/mongodb-js/mongosh
#
installkeg mongosh

#
# MongoDB Atlas CLI
#
# MongoDB Atlas CLI
#
# https://github.com/mongodb/mongodb-atlas-cli
#
if ! isCLAppInstalled atlas; then
    installkeg mongodb-atlas-cli
    confirm "Do you want to configure the MongoDB CLI now?" "atlas auth login"
fi

#
# MongoDB Compass
#
# MongoDB GUI client
#
# https://www.mongodb.com/products/compass
#
installcask mongodb-compass "MongoDB Compass"

#
# MQTT Explorer
#
# MQTT client
#
# https://github.com/thomasnordquist/MQTT-Explorer
#
installcask open-tap/casks/mqtt-explorer "MQTT Explorer"

#
# MySQL Workbench
#
# MySQL Client GUI
#
# https://github.com/mysql/mysql-workbench
#
installcask mysqlworkbench

#
# Newman
#
# Postman command-line collection runner
#
# https://github.com/postmanlabs/newman
#
installkeg newman

#
# npm Check Updates (ncu)
#
# Find newer versions of Node package dependencies
#
# https://github.com/raineorshine/npm-check-updates
#
installNodePackages npm-check-updates

#
# NumPy
#
# Python library for numerical computing
#
# https://github.com/numpy/numpy
#
# Notes: used by the backstage-with-fred skill to animate and place the lower thirds, and by backstage-description to find them and read their links
#
installPythonPackage numpy

#
# ollama
#
# open LLM local runner
#
# https://github.com/ollama/ollama
#
if installkeg ollama; then
    brew services start ollama
fi

#
# OpenAPI Validator
#
# OpenAPI linter & validator
#
# https://github.com/IBM/openapi-validator
#
installNodePackages ibm-openapi-validator

#
# Perl
#
# Perl programming language
#
# https://github.com/Perl/perl5
#
installAsdfPlugin perl 5.42.0

#
# pgAdmin 4
#
# PostgreSQL client
#
# https://github.com/pgadmin-org/pgadmin4
#
installcask pgadmin4 pgAdmin

#
# Bison
# Parser generator
# https://www.gnu.org/software/bison/
#
# Notes: needed for, and before the PHP install
#
installkeg bison

#
# re2c
# Generate C-based recognizers from regular expressions
# https://re2c.org
#
# Notes: needed for, and before the PHP install
#
installkeg re2c

#
# BZip2
#
# Data compressor
#
# https://sourceware.org/bzip2/
#
# Notes: needed for, and before the PHP install
#
installkeg bzip2

#
# PHP
#
# PHP programming language
#
# https://github.com/php/php-src
#
installAsdfPlugin php 8.4.10

#
# PHP_CodeSniffer
#
# PHP linter
#
# https://github.com/squizlabs/PHP_CodeSniffer
#
installkeg php-code-sniffer

#
# Pillow
#
# Python imaging library
#
# https://github.com/python-pillow/Pillow
#
# Notes: used by the backstage-with-fred skill to draw the text of the lower thirds
#
installPythonPackage pillow

#
# Postman
#
# GUI for managing, calling, and testing APIs
#
# https://postman.com
#
installcask postman

#
# PowerShell
#
# Cross-platform command-line shell task automation solution, a scripting language, and a configuration management framework
#
# https://github.com/PowerShell/PowerShell
#
installcask powershell

#
# Prettier
#
# Code formatter
#
# https://github.com/prettier/prettier
#
installkeg prettier

#
# Puppeteer
#
# Headless Chrome Node.js API for automation
#
# https://github.com/puppeteer/puppeteer
#
installNodePackages puppeteer

#
# PureScript
#
# A strongly-typed language that compiles to JavaScript
#
# https://github.com/purescript/purescript
#
installkeg purescript

#
# Pylint
#
# Python linter
#
# https://github.com/PyCQA/pylint/
#
installPythonApp pylint

#
# pytest
#
# Python tests framework
#
# https://github.com/pytest-dev/pytest
#
installPythonApp pytest

#
# Ruby
#
# Ruby programming language
#
# https://github.com/ruby/ruby
#
installAsdfPlugin ruby 3.4.5

#
# React Native CLI
#
# CLI for React Native development
#
# https://github.com/facebook/react-native
#
installkeg react-native-cli

#
# Rust
#
# Rust programming language
#
# https://github.com/rust-lang/rust
#
installAsdfPlugin rust 1.88.0

#
# S3cmd
#
# CLI for AWS S3
#
# https://github.com/s3tools/s3cmd
#
if ! isCLAppInstalled s3cmd; then
    installkeg s3cmd

    confirm "Do you want to configure s3cmd right now?" "s3cmd --configure"
fi

#
# secretlint
#
# Pluggable linting tool to prevent committing credential.
#
# https://github.com/secretlint/secretlint
#
installNodePackages secretlint
installNodePackages @secretlint/secretlint-rule-preset-recommend

#
# ShellCheck
#
# Shell scripts linter
#
# https://github.com/koalaman/shellcheck
#
installkeg shellcheck

#
# Steampipe
#
# Use SQL to query cloud infrastructure & more
#
# https://github.com/turbot/steampipe
#
installkeg steampipe

#
# Stern
#
# Multi pod and container log tailing for Kubernetes
#
# https://github.com/stern/stern
#
installkeg stern

#
# Stylelint
#
# CSS, SCSS, Sass, Less & SugarSS linter
#
# https://github.com/stylelint/stylelint
#
installkeg stylelint
installNodePackages stylelint-config-recommended

#
# Telnet
#
# Terminal emulation for logging into a remote hosts
#
# https://github.com/apple-oss-distributions/remote_cmds/tree/main/telnet
#
installkeg telnet

#
# Terraform
#
# Infrastructure as Code (IaC)
#
# https://github.com/hashicorp/terraform
#
installkeg hashicorp/tap/terraform

#
# TFLint
#
# Terraform Linter
#
# https://github.com/terraform-linters/tflint
#
if installkeg tflint --restore; then
    tflint --init
fi

#
# tfsec
#
# Terraform security scanner
#
# https://github.com/aquasecurity/tfsec
#
installkeg tfsec

#
# Twine
#
# Utilities for interacting with PyPI
#
# https://github.com/pypa/twine/
#
installPythonApp twine

#
# TypeScript
#
# JavaScript superset
#
# https://github.com/microsoft/TypeScript/
#
installkeg typescript

#
# UTM
#
# Virtual machine host
#
# https://github.com/utmapp/UTM
#
installcask utm

#
# vale
#
# Text validator
#
# https://github.com/errata-ai/vale
#
installkeg vale

#
# vultr-cli
#
# Vultr CLI
#
# https://github.com/vultr/vultr-cli
#
installkeg vultr/vultr-cli/vultr-cli

#
# Webhint
#
# Accessibility, speed, cross-browser compatibility analysis tool
#
# https://github.com/webhintio/hint
#
installNodePackages hint

#
# Webpack
#
# JavaScript bundler
#
# https://github.com/webpack/webpack
#
installkeg webpack

#
# Wheel
#
# Python wheel packaging tool
#
# https://github.com/pypa/wheel
#
installPythonPackage wheel

#
# woff2
#
# woff2 fonts tools
#
# https://github.com/google/woff2
#
# Notes: the binary for decompressing woff2 to otf is called woff2_decompress
#
installkeg woff2

#
# xcodes
#
# Xcode versions management
#
# https://github.com/XcodesOrg/xcodes
#
# Notes: to list runtimes `xcodes runtimes`
#
if ! isCLAppInstalled xcodes; then
    installkeg xcodesorg/made/xcodes
    xcodes runtimes install "iOS 18.5"
fi

#
# yamale
#
# YAML Schema validator
#
# https://github.com/23andMe/Yamale
#
installkeg yamale

#
# yamllint
#
# YAML files linter
#
# https://github.com/adrienverge/yamllint
#
installkeg yamllint

#
# Yarn
#
# npm alternative
#
# https://github.com/yarnpkg/yarn
#
# Notes:
#  - Installing with npm instead of Homebrew so it's easier when updating Node.js version with asdf
#
if ! isCLAppInstalled yarn; then
    installNodePackages yarn
    yarn config set --home enableTelemetry 0
    yarn set version stable
fi

#
# Yeoman
#
# Scaffolding tool
#
# https://github.com/yeoman/yeoman
#
installkeg yo

#
# yq
#
# YAML processor
#
# https://github.com/mikefarah/yq
#
installkeg yq

#
# Zig
#
# Programming language
#
# https://ziglang.org/
#
installAsdfPlugin zig 0.15.2

#
# ZShellCheck
#
# Zsh linter
#
# https://github.com/afadesigns/zshellcheck
#
installgem github.com/afadesigns/zshellcheck/cmd/zshellcheck@latest

######################
#                    #
# Command line tools #
#                    #
######################

displaySection "Command line tools"

#
# agg
#
# asciinema gif generator
#
# https://github.com/asciinema/agg
#
installkeg agg

#
# alex
#
# Text analyzer to catch insensitive, and inconsiderate writing
#
# https://github.com/get-alex/alex
#
installkeg alexjs

#
# Asciinema
#
# Terminal session recorder
#
# https://github.com/asciinema/asciinema
#
if ! isCLAppInstalled asciinema; then
    installkeg asciinema
    asciinema auth
    pausethescript "Authenticate with asciinema before continuing the installation script."
fi

#
# asimov
#
# Excludes developers dependencies automatically from Time Machine backups
#
# https://github.com/stevegrunwell/asimov
#
if ! isCLAppInstalled asimov; then
    installkeg asimov
    asimov
    sudo brew services start asimov
fi

#
# BackgroundRemover
#
# Image & video background remover
#
# https://github.com/nadermx/backgroundremover
#
installkeg backgroundremover

#
# Bandwhich
#
# Network utilization visualization terminal tool
#
# https://github.com/imsnif/bandwhich
#
installkeg bandwhich

#
# Bat
#
# A better cat
#
# https://github.com/sharkdp/bat
#
installkeg bat

#
# ccase
#
# Command line interface to convert strings into any case
#
# https://github.com/rutrum/ccase
#
#Create a cargo install function (if for now)
if ! isCLAppInstalled ccase; then
    cargo install ccase
fi

#
# Nerd Fonts
#
# Fonts collections aggregator
#
# https://github.com/ryanoasis/nerd-fonts
#
# Notes: Needed before Color LS
#
installcask font-hack-nerd-font

#
# OpenSSL
#
# SSL/TLS cryptography library
#
# https://github.com/openssl/openssl
#
# Notes: Version 1.1 is needed for Color LS. It needs to be installed before
#
installkeg openssl@1.1

#
# Color LS
#
# Beautifies the terminal's ls command
#
# https://github.com/athityakumar/colorls
#
if ! isCLAppInstalled colorls; then
    #Make an install Ruby app.
    gem install colorls
fi

#
# Coursera Downloader
#
# CLI to download Coursera courses
#
# https://github.com/coursera-dl/coursera-dl
#
installPythonApp coursera-dl

#
# diff-pdf
#
# Tool for visually comparing two PDF files
#
# https://github.com/vslavik/diff-pdf
#
installkeg diff-pdf

#
# empty-trash-cli
#
# CLI to empty the trash
#
# https://github.com/sindresorhus/empty-trash-cli
#
installNodePackages empty-trash-cli

#
# fd
#
# A simple, fast and user-friendly alternative to 'find'
#
# https://github.com/sharkdp/fd
#
installkeg fd

#
# FFmpeg
#
# Libraries and tools to process multimedia content like video, audio & more
#
# https://github.com/FFmpeg/FFmpeg
#
installkeg ffmpeg

#
# FFmpeg Full
#
# FFmpeg build with all the optional codecs, filters & libraries enabledw
#
# https://github.com/FFmpeg/FFmpeg
#
# Notes: used by Claude for my shorts skills to generate captions on videos
#
installkeg ffmpeg-full


#
# FFmpeg Quality Metrics
#
# CLI video quality metrics tool using FFmpeg
#
# https://github.com/slhck/ffmpeg-quality-metrics
#
installPythonApp ffmpeg-quality-metrics

#
# ffmpeg-progressbar-cli
#
# A colored progress bar for FFmpeg
#
# https://github.com/sidneys/ffmpeg-progressbar-cli
#
installNodePackages ffmpeg-progressbar-cli

#
# file-icon-cli
#
# Get the file or app icon as a PNG
#
# https://github.com/sindresorhus/file-icon-cli
#
installNodePackages file-icon-cli

#
# fzf
#
# A command-line fuzzy finder
#
# https://github.com/junegunn/fzf
#
# Notes:
# - fzf is a dependency for delete-gh-workflow-runs
#
installkeg fzf

#
# Ghostscript
#
# PostScript & PDF intepreter
#
# https://www.ghostscript.com
#
installkeg ghostscript

#
# gifsicle
#
# Create, manipulate, and optimize GIF images and animations
#
# https://github.com/kohler/gifsicle
#
installkeg gifsicle

#
# Home Assistant CLI
#
# Command-line utility for Home Assistant
#
# https://github.com/home-assistant-ecosystem/home-assistant-cli
#
# Notes: used by Claude to read and change my Home Assistant
#
installkeg homeassistant-cli

#
# htop
#
# Terminal interactive process viewer
#
# https://github.com/htop-dev/htop
#
installkeg htop

#
# HTTPie
#
# Terminal HTTP client
#
# https://github.com/httpie/httpie
#
installkeg httpie

#
# libsixel
#
# SIXEL image format encoder/decoder
#
# https://github.com/saitoha/libsixel
#
# Notes: img2sixel is the binary
#
installkeg libsixel

#
# LinkChecker
#
# cli tool to check all links from a website or specific page
#
# https://github.com/wummel/linkchecker
#
installPythonApp linkchecker

#
# lsusb
#
# Tool to list USB devices
#
# https://github.com/jlhonora/lsusb
#
installkeg lsusb

#
# LZip
#
# Lossless data compressor
#
# https://www.nongnu.org/lzip
#
installkeg lzip

#
# macchanger
#
# MAC address updater
#
# https://github.com/acrogenesis/macchanger
#
installkeg acrogenesis/macchanger/macchanger

#
# macos-focus-mode
#
# Control macOS Do Not Disturb from the command line
#
# https://github.com/arodik/macos-focus-mode
#
# Notes: used by MeetingBar AppleScript automation
#
if ! isCLAppInstalled macos-focus-mode; then
    installNodePackages macos-focus-mode
    macos-focus-mode install
fi

#
# markmap
#
# Markdown as mindmaps visualization tool
#
# https://github.com/markmap/markmap
#
installNodePackages markmap-cli

#
# mermaid-cli
#
# Mermaid CLI
#
# https://github.com/mermaid-js/mermaid-cli
#
installkeg mermaid-cli

#
# Miller
#
# CSV processor
#
# https://github.com/johnkerl/miller
#
installkeg miller

#
# ncdu-zig
#
# Command line disk usage analyzer
#
# https://code.blicky.net/yorhel/ncdu
#
installkeg ncdu

#
# nmap
#
# Network discovery and security auditing tool
#
# https://github.com/nmap/nmap
#
installkeg nmap

#
# Noti
#
# Monitor a process and trigger a notification when the process is done
#
# https://github.com/variadico/noti
#
installkeg noti

#
# OpenClaw CLI
#
# Personal AI assistant
#
# https://github.com/openclaw/openclaw
#
installkeg openclaw-cli

#
# osxphotos
#
# Export, query and manage the Apple Photos library from the command line
#
# https://github.com/RhetTbull/osxphotos
#
installkeg rhettbull/osxphotos/osxphotos

#
# Pandoc
#
# Markup converter
#
# https://github.com/jgm/pandoc
#
# Notes:
#  - Using it for my resume https://github.com/fharper/resume
#
installkeg pandoc

#
# pdf2svg
#
# PDF to SVG converter
#
# https://github.com/dawbarton/pdf2svg/
#
installkeg pdf2svg

#
# pdfcrack
#
# PDF Protection Brute Force Cracker
#
# https://sourceforge.net/projects/pdfcrack/
#
installkeg pdfcrack

#
# peco
#
# Simplistic interactive filtering tool
#
# https://github.com/peco/peco
#
installkeg peco

#
# pnpm
#
# npm alternative
#
# https://github.com/pnpm/pnpm
#
installkeg pnpm

#
# Poppler
#
# PDF rendering library
#
# https://poppler.freedesktop.org/
#
# Notes:
# - I use Poppler for the executables:
#     - pdfimages to extract images from PDFs
#     - pdffonts to list embedded fonts from PDFs
# .   - pdfinfo to get information from PDFs
#
installkeg poppler

#
# Public-ip-cli
#
# Get public IP
#
# https://github.com/sindresorhus/public-ip-cli
#
installNodePackages public-ip-cli

#
# QPDF
#
# Tools for and transforming and inspecting PDF files
#
# https://github.com/qpdf/qpdf
#
installkeg qpdf

#
# Rename
#
# CLI for renaming multiple files based on regex
#
# https://github.com/ap/rename
#
installkeg rename

#
# Ripgrep
#
# Recursively searches directories for a regex pattern
#
# https://github.com/BurntSushi/ripgrep
#
installkeg ripgrep

#
# rsync
#
# Fast incremental file transfer, newer than the macOS openrsync
#
# https://rsync.samba.org
#
# Notes: used by the backup function in .zsh_aliases
#
installkeg rsync

#
# Scout
#
# Reading, writing & converting JSON, Plist, YAML and XML files
#
# https://github.com/ABridoux/scout
#
# Notes: need to be installed with the tap since there is another one with the same name
#
installkeg abridoux/formulae/scout

#
# SleepWatcher
#
# Monitor system sleep/wake events
#
# https://www.bernhard-baehr.de
#
if ! isCLAppInstalled sleepwatcher; then
    brew install sleepwatcher
    brew services start sleepwatcher
fi

#
# speedtest-cli
#
# Internet bandwidth speed test
#
# https://github.com/sivel/speedtest-cli
#
# Notes: used by utils.zsh
#
installkeg speedtest-cli

#
# Stress
#
# Stress test your hardware
#
# https://github.com/resurrecting-open-source-projects/stress
#
installkeg stress

#
# svg-term-cli
#
# Convert tool for asciicast to animated SVG
#
# https://github.com/marionebl/svg-term-cli
#
installNodePackages svg-term-cli

#
# SVGO
#
# SVG Optimizer
#
# https://github.com/svg/svgo
#
installkeg svgo

#
# termdown
#
# Countdown timer & stopwatch
#
# https://github.com/trehn/termdown
#
installPythonApp termdown

#
# The Fuck
#
# Corrects your previous console command
#
# https://github.com/nvbn/thefuck
#
installkeg thefuck

#
# tldr-pages
#
# Consice commmunity-driven man pages
#
# https://github.com/tldr-pages/tldr
#
installkeg tldr

#
# topgrade
#
# upgrade everything with one tool
#
# https://github.com/topgrade-rs/topgrade
#
installkeg topgrade

#
# video-compare
#
# Visual split screen video comparaison tool
#
# https://github.com/pixop/video-compare
#
installkeg video-compare

#
# wget
#
# CLI download tool
#
# https://github.com/mirror/wget
#
installkeg wget

#
# whisper
#
# Speech-to-text model (audio transcription)
#
# https://github.com/openai/whisper
#
installcask openai-whisper

#
# wine
#
# Run Windows applications on macOS
#
# https://gitlab.winehq.org/wine/wine
#
installcask open-tap/casks/wine-stable

#
# wkhtmltopdf
#
# Convert HTML to PDF
#
# https://github.com/wkhtmltopdf/wkhtmltopdf
#
# Notes: Homebrew keg is disable, and this is the last release available.
#
if ! isCLAppInstalled wkhtmltopdf; then
    curl -L https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6-2/wkhtmltox-0.12.6-2.macos-cocoa.pkg --output wkhtmltopdf.pkg
    installPKG "wkhtmltopdf.pkg"
fi

#
# yt-dlp 
#
# Video downloader (YouTube & all)
#
# https://github.com/yt-dlp/yt-dlp
# https://github.com/ariya/phantomjs
#
installkeg yt-dlp

#
# zbar
#
# Barcodes & QR codes reader
#
# https://github.com/mchehab/zbar
#
installkeg zbar

#
# zsh-bench
#
# Benchmark for interactive Zsh
#
# https://github.com/romkatv/zsh-bench
#
# Note:
# - run a benchmark, use: $HOME/zsh-bench/zsh-bench
#
installFromGit https://github.com/romkatv/zsh-bench $HOME/zsh-bench


################
#              #
# Applications #
#              #
################

displaySection "Applications"

#
# 1Password Safari Extension
#
# 1Password  Safari integration
#
# https://apps.apple.com/us/app/1password-for-safari/id1569813296
#
if ! isAppInstalled "1Password for Safari"; then
    installFromAppStore "1Password Safari Extension" 1569813296
    open -a Safari
    pausethescript "Do the require steps inside of Safari to activate 1Password"
fi

#
# 2FHey
#
# AutoFill 2FA Codes
#
# https://github.com/SoFriendly/2fhey
#
if ! isAppInstalled "2FHey"; then
    downloadZip "$(read1Password item get "2FHey" --fields label="Download link")"
    mv 2FHey.app /Applications/2FHey.app
fi

#
# Actions
#
# Additional actions for the Shortcuts app
#
# https://github.com/sindresorhus/Actions
#
installFromAppStore "Actions" 1586435171

#
# Adobe Acrobat Reader
#
# PDF Reader
#
# https://www.adobe.com/ca/acrobat/pdf-reader.html
#
installcask adobe-acrobat-reader "Adobe Acrobat"

#
# Adobe Creative Cloud
#
# Stupid Adobe app that is needed to install properly other products
#
# https://www.adobe.com/ca/creativecloud.html
#
installcask adobe-creative-cloud "Creative Cloud"

#
# AnythingLLM
#
# Chat with your own documents using local AI models
#
# https://github.com/Mintplex-Labs/anything-llm
#
installcask anythingllm --restore
pullOllamaModel bge-m3
pullOllamaModel qwen3.8:27b

#
# Audacity
#
# Audio editor
#
# https://github.com/audacity/audacity
#
installcask audacity

#
# AutoMute
#
# Mute your laptop when your headphones disconnect
#
# https://github.com/yonilevy/automute
#
# Notes:
#  - AutoMute in Homebrew isn't the same application
#
installFromAppStore "AutoMute" 1118136179

#
# Calibre + DeDRM Tools
#
# Ebook Manager
# Ebook DRM Remover Calibre Plugin
#
# https://github.com/kovidgoyal/calibre
# https://github.com/noDRM/DeDRM_tools
#
if ! isAppInstalled calibre; then
    installcask calibre

    downloadLatestRelease noDRM/DeDRM_tools Calibre-DeDRM.zip
    unzip Calibre-DeDRM.zip "DeDRM_plugin.zip"
    rm Calibre-DeDRM.zip
    rm -rf __MACOSX #created by the unzip call

    open -a Calibre
    open .
    pausethescript "Install the DeDRM plugin into Calibre before continuing. In Calibre, go to 'Preferences', and under the 'Advanced' section, click on 'Plugins'. On the Plugins window, press the 'Load plugin from file' and drop the 'DeDRM_plugin.zip' file into the File window. Click 'Open', 'Yes', 'OK', 'Apply' & 'Close'. You can now quit Calibre."
    rm DeDRM_plugin.zip

    duti -s net.kovidgoyal.calibre org.idpf.epub-container all # ePub
    duti -s net.kovidgoyal.calibre dyn.ah62d4rv4ge80c8x1gq all #Kindle ebooks
fi

#
# Captin
#
# App that show the caps lock status
#
# https://captin.mystrikingly.com/
#
installcask captin

#
# Chromium Ungoogled
#
# Chromium without Google stuff
#
# https://github.com/Eloston/ungoogled-chromium#downloads
#
if ! isAppInstalled Chromium; then
    installcask eloston-chromium Chromium

    # Install the 1Password extension
    open -a "Chromium"
    /Applications/Chromium.app/Contents/MacOS/Chromium https://chrome.google.com/webstore/detail/1password-%E2%80%93-password-mana/aeblfdkhhhdcdjpifhhbdiojplfjncoa
fi

#
# Command X
#
# Finder's cut & paste
#
# https://sindresorhus.com/command-x
#
installkeg command-x

#
# Cryptomator
#
# Data encryption tool
#
# https://github.com/cryptomator/cryptomator
#
if ! isAppInstalled Cryptomator; then
    installcask cryptomator
    open -a Cryptomator
    getLicense Cryptomator
    pausethescript "Add your vault to Cryptomator"
fi

#
# CyberDuck
#
# FTP Client
#
# https://github.com/iterate-ch/cyberduck
#
if installcask cyberduck --restore; then
    getLicenseFile "Cyberduck" "license.cyberducklicense"
fi

#
# DaisyDisk
#
# Disk data & space analyzer
#
# https://daisydiskapp.com
#
if ! isAppInstalled DaisyDisk; then
    installcask daisydisk
    getLicense "DaisyDisk"
fi

#
# Deckset
#
# Presentation slides designing tool using Markdown
#
# https://www.deckset.com
#
installcask deckset

#
# Descript
#
# Video transcription & edition
#
# https://www.descript.com
#
installcask descript

#
# Discord
#
# Chat application
#
# https://discord.com/
#
installcask discord

#
# Disk Drill
#
# Data Recovery Tool
#
# https://www.cleverfiles.com/
#
installcask disk-drill "Disk Drill"

#
# DHS
#
# dylib hijack scanner
#
# https://objective-see.org/products/dhs.html
#
installcask dhs

#
# DuckDuckGo
#
# Browser
#
# https://duckduckgo.com
#
installcask duckduckgo

#
# Elgato Lights Control Center
#
# Elgato Lights Control App
#
# https://www.elgato.com/en/gaming/key-light
#
installcask elgato-control-center "Elgato Control Center"

#
# Elgato Stream Deck
#
# Elagto Stream Deck Configuration App
#
# https://www.elgato.com/en/gaming/stream-deck
#
installcask elgato-stream-deck "Elgato Stream Deck" --restore=streamdeck

#
# ExcalidrawZ
#
# Excalidraw app
#
# https://github.com/chocoford/ExcalidrawZ
#
if ! isAppInstalled ExcalidrawZ; then
    downloadLatestRelease chocoford/ExcalidrawZ excalidrawz.dmg
    installDMG excalidrawz.dmg true
fi

#
# Figma
#
# Vector Design Tool
#
# https://www.figma.com
#
if ! isAppInstalled Figma; then
    installcask figma
    duti -s com.figma.Desktop com.figma.document all #Figma
fi

#
# Firefox
#
# Browser
#
# https://www.mozilla.org/en-CA/firefox
#
if ! isAppInstalled Firefox; then
    installcask firefox

    # Install the 1Password extension
    open -a Firefox
    /Applications/Firefox.app/Contents/MacOS/Firefox https://addons.mozilla.org/en-CA/firefox/addon/1password-x-password-manager/
fi

#
# Gimp
#
# Image Editor
#
# https://www.gimp.org/
#
installcask gimp --restore

#
# Google Chrome
#
# Browser
#
# https://www.google.com/chrome
#
if ! isAppInstalled "Google Chrome"; then
    installcask google-chrome

    defaults write com.google.Chrome ExternalProtocolDialogShowAlwaysOpenCheckbox -bool true
    defaults write com.google.Chrome DisablePrintPreview -bool true
fi

#
# Gray
#
# Manage dark or light apparence individually by applications
#
# https://github.com/zenangst/Gray
#
installcask gray

#
# Hemingway
#
# Writing Readability Tool
#
# http://www.hemingwayapp.com
#
if ! isAppInstalled "Hemingway Editor"; then
    installDMG "$HOME/Documents/mac/Hemingway Editor 3.0.3/Hemingway Editor-3.0.3.dmg" false
fi

#
# HistoryHound
#
# Search browsers history with content (not just URLs or pages titles)
#
# https://www.stclairsoft.com/HistoryHound/
#
if ! isAppInstalled HistoryHound; then
    installcask historyhound
    open -a HistoryHound
    getLicense HistoryHound
fi

#
# Hyperduck
#
# Receive links from iOS even when offline
#
# https://sindresorhus.com/hyperduck
#
installFromAppStore "Hyperduck" 6444667067

#
# Insta360 Link Controller
#
# Insta360 Link webcam settings & controller
#
# https://www.insta360.com/download/insta360-link
#
installcask insta360-link-controller

#
# Keybase
#
# Secure messaging and file-sharing app
#
# https://github.com/keybase/client
#
# Notes: Homebrew version wasn't updated in a while
#
if ! isAppInstalled Keybase; then
    curl -L  https://prerelease.keybase.io/Keybase-arm64.dmg --output keybase.dmg
    installDMG keybase.dmg true
fi

#
# Keycastr
#
# Keystroke visualizer
#
# https://github.com/keycastr/keycastr
#
installcask keycastr

#
# Kindle
#
# Kindle app
#
# https://www.amazon.ca/b?ie=UTF8&node=2972705011
#
if ! isAppInstalled "Amazon Kindle"; then
    installFromAppStore "Kindle" 302584613
fi

#
# LibreOffice
#
# Office Suite
#
# https://www.libreoffice.org
#
# Notes: needed for the slide skill
#
installcask libreoffice

#
# Logi Options+
#
# Logitech Mouse Configurations App
#
# https://www.logitech.com/en-ca/software/logi-options-plus.html
#
# Notes
#   - Not using Homebrew as you need to run the installer, and do not know the full path because of the version number
#   - File name for the app is logioptionsplus, not "Logi Options+" in the "Applications" folder
#
if ! isAppInstalled logioptionsplus; then
    echo $fg[blue]"Starting the installation of Logi Options+"$reset_color
    downloadZip https://download01.logi.com/web/ftp/pub/techsupport/optionsplus/logioptionsplus_installer.zip

    open logioptionsplus_installer.app
    pausethescript "Wait for Logi Options+ installation to finish before continuing"
    rm -rf logioptionsplus_installer.app
fi

#
# Logitech Presentation
#
# Application to be able to use the Logitech Spotlight Remote Clicker
#
# https://www.logitech.com/en-ca/product/spotlight-presentation-remote
#
if [[ ! -d "/Library/Application Support/Logitech.localized/Logitech Presentation.localized/Logitech Presentation.app" ]]; then
    installcask logitech-presentation
    cd /opt/homebrew/Caskroom/logitech-presentation/*/

    open "LogiPresentation Installer.app"
    pausethescript "Wait for the Logitech Presentation application to finish before continuing."

    rm "LogiPresentation Installer.app"
    cd -

    #TODO: add Input Monitoring Permissions
    #TODO: add Accessibility Permissions
fi

#
# Mac Task Scheduler
#
# Launchd GUI
#
# https://github.com/ArdaxHz/mac-task-scheduler
#
if ! isAppInstalled "Mac Task Scheduler"; then
    downloadLatestRelease ArdaxHz/mac-task-scheduler MacTaskScheduler.dmg
    installDMG MacTaskScheduler.dmg true
fi

#
# Microsoft Edge
#
# Browser
#
# https://www.microsoft.com/en-us/edge
#
if ! isAppInstalled "Microsoft Edge"; then
    installcask microsoft-edge

    # Install the 1Password extension
    open -a "Microsoft Edge"
    "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge" https://microsoftedge.microsoft.com/addons/detail/1password-%E2%80%93-password-mana/dppgmdbiimibapkepcbdbmkaabgiofem
fi

#
# MindNode
#
# Mindmap app
#
# Installing the version I paid for before they moved to subscriptions
#
# https://mindnode.com
#
if ! isAppInstalled MindNode; then
    unzip $HOME/Documents/mac/MindNode/MindNode.zip
    mv MindNode.app /Applications/
fi

#
# Muzzle
#
# Set Do Not Disturb mode when screen sharing in video calls
#
# https://muzzleapp.com
#
if ! isAppInstalled Muzzle; then
    installcask muzzle
    giveAccessibilityPermission Muzzle
fi

#
# NeewerLite
#
# Control Neewer lights over Bluetooth
#
# https://github.com/keefo/NeewerLite
#
if ! isAppInstalled NeewerLite; then
    downloadLatestRelease keefo/NeewerLite neewerlite.dmg --filter '\.dmg$'
    installDMG neewerlite.dmg true
fi

#
# OBS
#
# Video Studio
#
# https://github.com/obsproject/obs-studio
#
installcask obs

#
# Online Check
#
# Only status in menubar
#
# https://sindresorhus.com/online-check
#
installFromAppStore "Online Check" 6504709660

#
# OpenSCAD
#
# 3D (CAD) model editor
#
# https://github.com/openscad/openscad
#
installcask open-tap/casks/openscad

#
# OpenVPN Connect
#
# OpenVPN Client
#
# https://openvpn.net/client/
#
# Notes: Needed at Tiugo
#
installcask openvpn-connect "OpenVPN Connect"

#
# Opera
#
# Browser
#
# https://www.opera.com
#
if ! isAppInstalled Opera; then
    installcask opera

    # Install the 1Password extension
    open -a Opera
    /Applications/Opera.app/Contents/MacOS/Opera https://chrome.google.com/webstore/detail/1password-%E2%80%93-password-mana/aeblfdkhhhdcdjpifhhbdiojplfjncoa
fi

#
# Opera GX
#
# Browser
#
# https://www.opera.com/gx
#
if ! isAppInstalled "Opera GX"; then
    installcask opera-gx

    # Install the 1Password extension
    open -a "Opera GX"
    "/Applications/Opera GX.app/Contents/MacOS/Opera" https://chrome.google.com/webstore/detail/1password-%E2%80%93-password-mana/aeblfdkhhhdcdjpifhhbdiojplfjncoa
fi

#
# Paprika Recipe Manager
#
# Recipes manager
#
# https://www.paprikaapp.com
#
installFromAppStore "Paprika Recipe Manager 3" 1303222628

#
# Parcel
#
# Deliveries tracking
#
# https://parcelapp.net
#
installFromAppStore "Parcel" 375589283

#
# Pika
#
# Color Picker
#
# https://github.com/superhighfives/pika
#
installcask pika

#
# Riverside Studio
#
# Streaming app for Riverside
#
# https://riverside.com
#
installcask riverside-studio

#
# Raspberry Pi Imager
#
# Raspberry Pi imaging utility
#
# https://github.com/raspberrypi/rpi-imager
#
installcask raspberry-pi-imager "Raspberry Pi Imager"

#
# Shareful
#
# Add additional options to the macOS share menu
#
# https://sindresorhus.com/shareful
#
installFromAppStore Shareful 1522267256

#
# Signal
#
# Encrypted messaging app
#
# https://github.com/signalapp/Signal-Desktop
#
installcask signal

#
# Sim Daltonism
#
# Color blindness simulation
#
# https://github.com/michelf/sim-daltonism/
#
installcask sim-daltonism "Sim Daltonism"

#
# Sloth
#
# Displays all open files and sockets in use by all running processes on your system
#
# https://sveinbjorn.org/sloth
#
installcask sloth

#
# Speedtest
#
# Speed test application
#
# https://www.speedtest.net
#
# Notes:
#  - It's more accurate than the CLI
#
installFromAppStore Speedtest 1153157709

#
# stats
#
# menubar system monitor stats
#
# https://github.com/exelban/stats
#
installcask stats --restore

#
# Synergy
#
# Keyboard & mouse devices sharing
#
# https://symless.com/synergy
#
if ! isAppInstalled Synergy; then
    open https://symless.com/synergy/download
    pausethescript 'Manually download and install Synergy'
    /usr/libexec/PlistBuddy -c "Delete :KeepAlive" ~/Library/LaunchAgents/com.symless.synergy3.plist
fi

#
# TestFlight
#
# Apple beta testing
#
# https://developer.apple.com/testflight/
#
installFromAppStore "TestFlight" 899247664

#
# The Switcheroo
#
# OBS Studio dock with one button per recording mode
#
# https://github.com/fharper/the-switcheroo
#
if [[ ! -d "$HOME/Library/Application Support/obs-studio/plugins/the-switcheroo.plugin" ]]; then
    installcask fharper/tap/the-switcheroo "The Switcheroo"
else
    echo $fg[green]"Skipped $fg[blue]The Switcheroo$fg[green] already installed"$reset_color
fi

#
# The Unarchiver
#
# Compress & extract GUI app supporting RAR, ZIP & more
#
# https://theunarchiver.com
#
if ! isAppInstalled "The Unarchiver"; then
    installcask the-unarchiver
    duti -s com.macpaw.site.theunarchiver com.rarlab.rar-archive all # RAR
fi

#
# TigerVNC
#
# VNC client
#
# https://github.com/TigerVNC/tigervnc
#
installcask tigervnc

#
# TV
#
# The Office for offline viewing
#
# https://www.apple.com/ca/apple-tv-app/
#
if [[ ! -d "$HOME/Movies/TV/Media.localized/TV Shows/The Office" ]]; then

    # Download The Office only if HDD has at least 500GB available
    local hddleft=$(diskutil info /dev/disk3s1 | grep "Container Free Space" | grep -o '[0-9]*\.[0-9]*')

    if (( $(echo "$hddleft > 500" | bc -l) )); then
        open -a TV
        pausethescript "Sign into the TV app & start the download the whole series The Office US before continuing."
    fi
fi

#
# Typora
#
# Markdown distraction-free writing tool
#
# https://typora.io
#
if ! isAppInstalled Typora; then
    installcask typora
    open -a Typora
    getLicense Typora
fi

#
# UPS Power Monitor
#
# Menubar UPS monitoring
#
# https://apps.dniklewicz.com/ups-mac/
#
installFromAppStore "UPS Power Monitor" 1500180529

#
# VLC
#
# Video Player
#
# https://github.com/videolan/vlc
#
if installcask vlc --restore; then
    duti -s org.videolan.vlc public.3gpp all #3gp
    duti -s org.videolan.vlc audio/x-hx-aac-adts all #aac
    duti -s org.videolan.vlc public.avi all #avi
    duti -s org.videolan.vlc com.apple.m4a-audio all #M4A
    duti -s org.videolan.vlc com.apple.m4v-video all #m4v
    duti -s org.videolan.vlc com.apple.quicktime-movie all #mov
    duti -s org.videolan.vlc public.mp3 all #mp3
    duti -s org.videolan.vlc public.mpeg-4 all #mp4
    duti -s org.videolan.vlc com.microsoft.waveform-audio all #wav
    duti -s org.videolan.vlc org.webmproject.webm all #webm
fi

#
# Vivid
#
# Boost Apple screens & monitors brithness
#
# https://www.getvivid.app
#
if ! isAppInstalled Vivid; then
    installcask vivid
    open -a Vivid
    getLicense Vivid
fi

#
# volumeHUD
#
# Bring back the pre-Tahoe macOS volume and brightness HUDs
#
# https://github.com/dannystewart/volumeHUD
#
installcask dannystewart/apps/volumehud volumeHUD

#
# WhatsApp
#
# Messaging app
#
# https://www.whatsapp.com
#
if ! isAppInstalled WhatsApp; then
    installcask whatsapp
    dockutil --add /Applications/WhatsApp.app/ --allhomes
fi

#
# Zen Browser
#
# Browser
#
# https://github.com/zen-browser/desktop
#
if ! isAppInstalled Zen; then
    installcask zen-browser

    /Applications/Zen.app/Contents/MacOS/zen https://addons.mozilla.org/en-CA/firefox/addon/1password-x-password-manager/
fi


#########
#       #
# Fonts #
#       #
#########

displaySection "Fonts"

installfont font-alex-brush
installfont font-archivo-narrow
installfont font-arial
installfont font-blackout
installfont font-caveat-brush
installfont font-dancing-script
installfont font-dejavu
installfont font-fira-code
installfont font-fira-mono
installfont font-fira-sans
installfont font-fontawesome
installfont font-gidole
installfont font-hack
installfont font-leckerli-one
installfont font-montserrat
installfont font-nunito
installfont font-nunito-sans
installfont font-open-sans
installfont font-pacifico
installfont font-rancho
installfont font-roboto
fnt inter #Backstage with Fred low tier font
cp ~/Documents/mac/Fonts/* ~/Library/Fonts/


####################################################################
#                                                                  #
# macOS Applications File Types Default                            #
#                                                                  #
# Find the app bundle identifier                                   #
# mdls -name kMDItemCFBundleIdentifier -r /Applications/Photos.app #
#                                                                  #
# Find the file UTI (Uniform Type Identifiers)                     #
# mdls -name kMDItemContentTypeTree $HOME/init.lua                 #
#                                                                  #
# Notes:                                                           #
#  - Non MacOS application have their file type associated with    #
#    them where they are installed                                 #
#                                                                  #
####################################################################

displaySection "macOS Applications File Types Default"

# Preview
duti -s com.apple.Preview public.standard-tesselated-geometry-format all #3D CAD
duti -s com.apple.Preview public.avif all #AVIF
duti -s com.apple.Preview com.canon.cr3-raw-image all #CR3
duti -s com.apple.Preview public.heic all #HEIC
duti -s com.apple.Preview com.nikon.raw-image all #NEF
duti -s com.apple.Preview com.adobe.pdf all #PDF
duti -s com.apple.Preview  public.png all # PNG
duti -s com.apple.Preview org.openxmlformats.presentationml.presentation all #PPTX
duti -s com.apple.Preview com.adobe.photoshop-image all # PSD (Photoshop)
duti -s com.apple.Preview org.webmproject.webp all #WebP


#########
#       #
# Games #
#       #
#########

displaySection "Games"

#
# Chess
#
# https://chess.com
#
installFromAppStore "Chess" 329218549

#
# Epic Games
#
# Epic Games library management
#
# https://www.epicgames.com
#
if ! isAppInstalled "Epic Games Launcher"; then
    installcask epic-games
    # TODO: add keystroke permission
fi

#
# OpenEmu
#
# Retro video games emulation
#
# https://github.com/OpenEmu/OpenEmu
#
installcask open-tap/casks/openemu

#
# Steam
#
# Game platform
#
# https://store.steampowered.com
#
installcask steam


###########################
#                         #
# Dock Applications Order #
#                         #
###########################

displaySection "Dock Applications Order"

echo $fg[blue]"The Dock will restart a couple of time, giving a flashing impression: it's normal\n"$reset_color
dockutil --move 'Brave Browser' --position end --allhomes
dockutil --move 'Thunderbird' --position end --allhomes
dockutil --move 'Notion' --position end --allhomes
dockutil --move 'Todoist' --position end --allhomes
dockutil --move 'Slack' --position end --allhomes
dockutil --move 'Visual Studio Code' --position end --allhomes
dockutil --move 'Ghostty' --position end --allhomes
dockutil --move 'Spotify' --position end --allhomes
dockutil --move '1Password' --position end --allhomes
dockutil --move 'Photos' --position end --allhomes
dockutil --move 'Caprine' --position end --allhomes
dockutil --move 'WhatsApp' --position end --allhomes
dockutil --move 'Messages' --position end --allhomes
dockutil --move 'Antidote 11' --position end --allhomes


###############
#             #
# Final Steps #
#             #
###############

displaySection "Final Steps"

#
# Monolingual
#
# Remove unnecessary language resources from macOS
#
# https://github.com/IngmarStein/Monolingual
#
if ! isAppInstalled Monolingual; then
    installcask monolingual
    open -a Monolingual
    pausethescript "Use Monolingual to remove unused languages files before continuing"
fi

#
# Time Machine backup
#
# Unmount the backup used to restore the applications settings
#
unmountTimeMachineBackup /private/tmp/timemachine-backup

echo $fg[blue]"\nEverything has been installed & configured on you new laptop, congratulations!"$reset_color
