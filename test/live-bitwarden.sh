#!/usr/bin/env rayvn-bash
# shellcheck shell=bash

# Tests wardn's Bitwarden backup and restore against a real Bitwarden account: a development account, never one with
# real data, since it empties the vault. Not run by 'rayvn test' (it needs a live account); run it by hand. See usage.

usage() {
    echo
    show bold "Test Bitwarden backups and restores against a development account, with a test vault."
    echo
    show "Usage:" bold blue "${scriptName}" "COMMAND [-y]"
    echo
    echo "    round-trip  Empty the vault, load the test vault, check it, back it up with valt, empty the vault, restore"
    echo "                the backup with valt, and check the vault again. The backup's key is made for the run, and"
    echo "                its passphrase is neither shown nor asked for."
    echo "    load        Load the test vault into the empty vault, and check it."
    echo "    check       Check that the vault holds the test vault: items, folders and attachments."
    echo "    empty       Delete every item and folder in the vault, permanently."
    echo "    fixture     Show where the test vault is, making it if needed (--new to make it again)."
    echo
    echo "    -y, --yes                Empty the vault without asking (it is not asked if it holds only test data)."
    echo "    --debug...               The rayvn debug options, e.g. --debug-tty ."
    echo "    -h, --help               Print this help message."
    echo
    show "Set" bold "WARDN_DEV_BW_EMAIL" "to the email address of the development account: the script refuses any"
    show "other. It uses your session if" bold "BW_SESSION" "is set and unlocked (e.g. by" bold "login" \
         "from the wardn profile);"
    show "else it logs in as a backup does (to" bold "WARDN_SERVER_URL" glue ", if set), and out again when done."
    show "The test vault is made once, in" path "${ configDirPath -p wardn "${fixtureDirName}"; }" glue \
         ", and holds only made-up data."
    bye "$@"
}

main() {
    init "$@"
    case ${command} in
        round-trip) roundTrip ;;
        load) assertDevVault; loadFixture; checkVault "Checking the loaded vault" ;;
        check) assertDevVault; checkVault "Checking the vault" ;;
        empty) assertDevVault; emptyVault ;;
        fixture) showFixture ;;
    esac
}

init() {
    declare -gr fixtureDirName='live-test-vault'
    declare -g command='' newFixture=0 yes=0
    declare -g keyFile=''
    while (( $# )); do
        case "$1" in
            -h | --help) usage ;;
            --debug*) setDebug "$@"; shift $? ;;
            round-trip | load | check | empty | fixture) command="$1" ;;
            --new) newFixture=1 ;;
            -y | --yes) yes=1 ;;
            *) usage "Unknown option:" literal "$1" ;;
        esac
        shift
    done
    [[ -n ${command} ]] || usage
    declare -g fixtureDir; fixtureDir="${ configDirPath -p wardn "${fixtureDirName}"; }"
    declare -g serverUrl='' loggedIn=0
    declare -g workDir; workDir="${ makeTempDir; }"
}

# The round trip: empty, load, check, back up, empty, restore, check.

roundTrip() {
    assertDevVault
    makeTestKey
    emptyVault
    loadFixture
    checkVault "Checking the loaded vault"

    showHeader "Backing up with valt"
    local backupDir="${workDir}/backup"
    mkdir "${backupDir}" || fail
    valt backup wardn/bitwarden -y -o "${backupDir}" -i "${keyFile}" || fail "the backup failed"
    local -a backups=("${backupDir}"/*.valt)
    [[ -f ${backups[0]} ]] || fail "the backup made no .valt file"

    emptyVault -y

    showHeader "Restoring with valt"
    mkdir "${workDir}/restored" || fail
    valt restore "${backups[0]}" -o "${workDir}/restored" -i "${keyFile}" || fail "the restore failed"

    checkVault "Checking the restored vault"
    echo
    show success "The round trip passed: the restored vault holds the test vault."
}

# Makes a valt key pair for this run, in its temp dir, with a random passphrase that is never shown: valt is given it
# in rayvnTest_ValtKeyPassphrase (its hook for a known passphrase), so that it neither asks for it nor checks its
# strength. Sets keyFile. The key, which protects only made-up data, is deleted with the temp dir on exit.

makeTestKey() {
    local dir="${workDir}/key" pubFile
    mkdir "${dir}" || fail
    declare -gx rayvnTest_ValtKeyPassphrase
    rayvnTest_ValtKeyPassphrase="${ openssl rand -base64 32; }" || fail "could not make a passphrase"
    local skipKeyPassphraseAdvice=1
    newValtKeys live-test "${dir}" pubFile keyFile > /dev/null || fail "could not make the test key"
}

# Fails unless the vault is unlocked, logged in to the account WARDN_DEV_BW_EMAIL names: with your session, if
# BW_SESSION is set and unlocked, else by logging in (see logIn). Only reads until then. Exports what valt's bitwarden
# source needs to use this session (rather than log in, and out, itself) and the server it is on.

assertDevVault() {
    [[ -n ${WARDN_DEV_BW_EMAIL:-} ]] ||
        fail "Set WARDN_DEV_BW_EMAIL to the email address of the development account, whose vault this empties."
    if [[ -z ${BW_SESSION:-} || ${ bw status | jq -r '.status'; } != unlocked ]]; then
        logIn
    fi
    local status; status="${ bw status; }" || fail "could not get the vault's status"
    local state email
    state="${ jq -r '.status' <<< "${status}"; }"
    email="${ jq -r '.userEmail // ""' <<< "${status}"; }"
    serverUrl="${ jq -r '.serverUrl // "https://vault.bitwarden.com"' <<< "${status}"; }"
    [[ ${state} == unlocked ]] || fail "The vault is" literal "${state}" error "rather than unlocked: log in first."
    [[ ${email,,} == "${WARDN_DEV_BW_EMAIL,,}" ]] ||
        fail "Logged in as" literal "${email}" error "rather than WARDN_DEV_BW_EMAIL" literal "${WARDN_DEV_BW_EMAIL}" \
             error "(the development account)."
    declare -gx WARDN_USE_PARENT_SESSION=1 WARDN_SERVER_URL="${serverUrl}"
    show "Using the" bold literal "${email}" "vault at" url "${serverUrl}" glue "."
}

# Logs in to and unlocks the vault as a backup does (see openVault: with an API key, if BW_CLIENTID is set), at
# WARDN_SERVER_URL or the default server, and logs out on exit, however the script ends.

logIn() {
    checkBitwardenCli
    openVault "${WARDN_SERVER_URL:-https://vault.bitwarden.com}"
    declare -g loggedIn=1
    addExitHandler logOut
}

logOut() {
    (( loggedIn )) || return 0
    logoutFromVault
    declare -g loggedIn=0
    show "Logged out of the vault."
}

# Deletes every item and folder in the vault, permanently, asking first unless it holds only test data (see
# holdsOnlyTestData) or -y (or --yes) was given.

emptyVault() {
    local ask=$(( ! yes ))
    [[ $1 == -y ]] && ask=0
    showHeader "Emptying the vault"
    bw sync > /dev/null || fail "could not sync the vault"
    local vault; vault="${ bw export --format json --raw; }" || fail "could not export the vault"
    local -a itemIds folderIds
    mapfile -t itemIds < <(jq -r '.items // [] | .[].id' <<< "${vault}")
    mapfile -t folderIds < <(jq -r '.folders // [] | .[].id' <<< "${vault}")
    if (( ! ${#itemIds[@]} && ! ${#folderIds[@]} )); then
        echo "The vault is empty."
        return 0
    fi
    if (( ask )) && holdsOnlyTestData "${vault}"; then
        echo "The vault holds only test data, so it is emptied without asking."
    elif (( ask )); then
        local choice
        confirm "Delete all ${ plural ${#itemIds[@]} item; } and ${ plural ${#folderIds[@]} folder; } in the vault, permanently?" \
            no yes choice || bye
        (( choice == 1 )) || bye
    fi
    local id n=0 spinnerId total=$(( ${#itemIds[@]} + ${#folderIds[@]} ))
    startSpinner spinnerId "Deleting items and folders"
    for id in "${itemIds[@]}"; do
        updateSpinner spinnerId "Deleting items and folders: $(( ++n )) of ${total}"
        bw delete item "${id}" --permanent > /dev/null || fail "could not delete item ${id}"
    done
    for id in "${folderIds[@]}"; do
        updateSpinner spinnerId "Deleting items and folders: $(( ++n )) of ${total}"
        bw delete folder "${id}" > /dev/null || fail "could not delete folder ${id}"
    done
    stopSpinner spinnerId " ${successCheckMark}" # after the last count, from the space after it
}

# Succeeds if a vault export holds only test data: each of its folders and items (compared as check does, so without
# restore notes) is in the test vault. Not all of them need be, e.g. after a load or restore was interrupted.
# Args: export

holdsOnlyTestData() {
    [[ -f ${fixtureDir}/vault.json ]] || return 1
    local dir; dir="${ makeTempDir; }"
    printf '%s' "$1" > "${dir}/vault.json" || fail
    normalizedVault "${fixtureDir}/vault.json" > "${dir}/expected.json" || fail
    normalizedVault "${dir}/vault.json" > "${dir}/actual.json" || fail
    jq -e --slurpfile expected "${dir}/expected.json" \
        '(.folders - $expected[0].folders | length == 0) and (.items - $expected[0].items | length == 0)' \
        "${dir}/actual.json" > /dev/null
}

# Loads the test vault into the empty vault with restoreVault, as a restore would, then deletes the note it adds.

loadFixture() {
    showHeader "Loading the test vault"
    ensureFixture
    assertVaultEmpty "${serverUrl}"
    local dir="${workDir}/load"
    cp -R "${fixtureDir}" "${dir}" || fail # restoreVault writes its import file into the directory
    local items folders attachments
    restoreVault "${dir}" "the live test vault" items folders attachments
    deleteRestoreNote
    show "Loaded ${ plural ${items} item; }, ${ plural ${folders} folder; } and ${ plural ${attachments} attachment; }" \
         "${successCheckMark}"
}

deleteRestoreNote() {
    local id
    local -a ids=()
    mapfile -t ids < <(bw list items --search "${ restoreNoteName; }" |
        jq -r --arg name "${ restoreNoteName; }" '.[] | select(.name == $name) | .id')
    for id in "${ids[@]}"; do
        bw delete item "${id}" --permanent > /dev/null || fail "could not delete the restore note"
    done
}

# Checks the vault against the test vault, ignoring what Bitwarden generates (ids, dates) and restore notes: its
# folders, its items and their folders (by name), then each attachment, by its item, file name and hash. Syncs first,
# so that it checks what the server holds.

checkVault() {
    showHeader "$1"
    ensureFixture
    bw sync > /dev/null || fail "could not sync the vault"
    local dir; dir="${ makeTempDir; }"
    bw export --format json --raw > "${dir}/vault.json" || fail "could not export the vault"
    bw list items > "${dir}/items.json" || fail "could not list the vault's items"

    local failed=0
    normalizedVault "${fixtureDir}/vault.json" > "${dir}/expected-vault.json" || fail
    normalizedVault "${dir}/vault.json" > "${dir}/actual-vault.json" || fail
    if diff -u "${dir}/expected-vault.json" "${dir}/actual-vault.json" > "${dir}/vault.diff"; then
        show "Folders and items match:" "${ jq '.folders | length' "${dir}/expected-vault.json"; } folders," \
             "${ jq '.items | length' "${dir}/expected-vault.json"; } items ${successCheckMark}"
    else
        show error "Folders or items differ" "(- the test vault, + the vault):"
        cat "${dir}/vault.diff"
        failed=1
    fi

    fixtureAttachments > "${dir}/expected-attachments.txt" || fail
    vaultAttachments "${dir}/items.json" "${dir}/vault.json" "${dir}/attachments" "${dir}/actual-attachments.txt"
    if diff -u "${dir}/expected-attachments.txt" "${dir}/actual-attachments.txt" > "${dir}/attachments.diff"; then
        show "Attachments match:" "${ plural $(( ${ wc -l < "${dir}/expected-attachments.txt"; } )) file; }" \
             "by item, folder, name and hash ${successCheckMark}"
    else
        show error "Attachments differ" "(- the test vault, + the vault; item, folder, file name, hash):"
        cat "${dir}/attachments.diff"
        failed=1
    fi
    (( failed )) && fail "The vault does not hold the test vault."
    return 0
}

# Outputs a vault export, comparable between vaults: sorted folder names, and sorted items with their folder by name
# rather than id; without ids, dates, attachments (checked separately) or restore notes; and without empty values
# (null, "", [], {}, false, 0), which Bitwarden adds or drops. Args: exportFile

normalizedVault() {
    jq -S --arg note "${ restoreNoteName; }" '
        (.folders // [] | map({(.id): .name}) | add // {}) as $folders
        | {folders: [.folders // [] | .[].name] | sort,
           items: [.items // [] | .[] | select(.name != $note)
                   | .folder = $folders[.folderId // ""]
                   | del(.id, .folderId, .organizationId, .collectionIds, .revisionDate, .creationDate,
                         .deletedDate, .attachments, .key, .login.passwordRevisionDate)
                   | .passwordHistory |= (if . then map(del(.lastUsedDate)) else . end)
                   | walk(if type == "object"
                          then with_entries(select(.value | IN(null, "", [], {}, false, 0) | not)) else . end)]
                  | sort_by(tojson)}' "$1"
}

# Outputs a line for each attachment in the test vault, as attachmentLine does, sorted.

fixtureAttachments() {
    local -A places=()
    itemPlaces places "${fixtureDir}/vault.json" "${fixtureDir}/vault.json"
    local file itemId
    local -a lines=()
    while IFS= read -r -d '' file; do
        itemId="${file%/*}"; itemId="${itemId##*/}"
        lines+=("${ attachmentLine "${places[${itemId}]}" "${file##*/}" "${file}"; }")
    done < <(find "${fixtureDir}/attachments" -mindepth 2 -maxdepth 2 -type f -print0)
    (( ${#lines[@]} )) && printf '%s\n' "${lines[@]}" | sort
    return 0
}

# Downloads each attachment in the vault into a directory, and writes a line for each to a file, as fixtureAttachments
# outputs them. Not to stdout, which the spinner shows its progress on.
# Args: itemsFile (from bw list items) exportFile (from bw export, for the folder names) dir linesFile

vaultAttachments() {
    local itemsFile="$1" exportFile="$2" dir="$3" linesFile="$4"
    : > "${linesFile}" || fail
    local -A places=()
    itemPlaces places "${itemsFile}" "${exportFile}"
    local -a pairs=() lines=()
    mapfile -t pairs < <(jq -r '.[] | .id as $id | .attachments[]? | [$id, .id] | @tsv' "${itemsFile}")
    (( ${#pairs[@]} )) || return 0
    mkdir -p "${dir}" || fail
    local pair itemId attachmentId fileName file spinnerId n=0
    startSpinner spinnerId "Downloading attachments"
    for pair in "${pairs[@]}"; do
        IFS=$'\t' read -r itemId attachmentId <<< "${pair}"
        updateSpinner spinnerId "Downloading attachments: $(( ++n )) of ${#pairs[@]}"
        fileName="${ jq -r --arg item "${itemId}" --arg attachment "${attachmentId}" \
            '.[] | select(.id == $item) | .attachments[] | select(.id == $attachment) | .fileName' "${itemsFile}"; }"
        file="${dir}/${attachmentId}"
        bw get attachment "${attachmentId}" --itemid "${itemId}" --output "${file}" < /dev/null > /dev/null 2>&1 ||
            fail "could not download" literal "${fileName}"
        lines+=("${ attachmentLine "${places[${itemId}]}" "${fileName}" "${file}"; }")
    done
    stopSpinner spinnerId " ${successCheckMark}" # after the last count, from the space after it
    printf '%s\n' "${lines[@]}" | sort > "${linesFile}" || fail
}

# Fills an associative array: item id → "name<TAB>folder name". Args: mapRef itemsFile (an export, or bw list items)
# exportFile (for the folder names)

itemPlaces() {
    local -n _ipPlacesRef=$1
    local _ipId _ipPlace
    while IFS= read -r -d '' _ipId && IFS= read -r -d '' _ipPlace; do
        _ipPlacesRef[${_ipId}]="${_ipPlace}"
    done < <(jq -nj --slurpfile items "$2" --slurpfile export "$3" '
        ($export[0].folders // [] | map({(.id): .name}) | add // {}) as $folders
        | ($items[0] | if type == "array" then . else .items end)[]
        | .id, "\u0000", "\(.name)\t\($folders[.folderId // ""] // "")", "\u0000"')
}

# Outputs "item<TAB>folder<TAB>file name<TAB>sha256" for an attachment. Args: place (from itemPlaces) fileName file

attachmentLine() {
    printf '%s\t%s\t%s\n' "$1" "$2" "${ openssl dgst -sha256 -r "$3" | gawk '{print $1}'; }"
}

showFixture() {
    (( newFixture )) && { rm -rf "${fixtureDir}" || fail; }
    ensureFixture
    show "The test vault:" path "${fixtureDir}"
    local file
    while IFS= read -r file; do
        echo "    ${file#"${fixtureDir}/"}"
    done < <(find "${fixtureDir}" -type f | sort)
}

# Makes the test vault, if not made already: vault.json, in bw's unencrypted JSON export format, and
# attachments/ITEM_ID/FILE_NAME, the layout restoreVault takes. It is kept, so that check can compare a vault loaded by
# an earlier run: its SSH key is generated, and so differs each time it is made. All its data is made up.

ensureFixture() {
    [[ -f ${fixtureDir}/vault.json ]] && return 0
    binaryPath ssh-keygen > /dev/null
    binaryPath openssl > /dev/null
    local dir="${fixtureDir}"
    mkdir -p "${dir}/attachments" || fail

    # An SSH key, made for the test vault

    local keyDir; keyDir="${ makeTempDir; }"
    ssh-keygen -q -t ed25519 -N '' -C 'live-test-vault' -f "${keyDir}/key" || fail "could not make an SSH key"
    local sshPrivate sshPublic sshFingerprint
    readFile "${keyDir}/key" sshPrivate
    readFile "${keyDir}/key.pub" sshPublic
    sshFingerprint="${ ssh-keygen -l -E sha256 -f "${keyDir}/key.pub" | gawk '{print $2}'; }"

    # The items. Ids are made up: restoreVault maps them to the new ones, using the attachment directory names.

    jq -n --arg sshPrivate "${sshPrivate}" --arg sshPublic "${sshPublic}" --arg sshFingerprint "${sshFingerprint}" '
    {
      encrypted: false,
      folders: [
        {id: "f0000000-0000-4000-8000-000000000001", name: "Recovery"},
        {id: "f0000000-0000-4000-8000-000000000002", name: "Finance"},
        {id: "f0000000-0000-4000-8000-000000000003", name: "Finance/Banks"},
        {id: "f0000000-0000-4000-8000-000000000004", name: "Café ☕ notes"}
      ],
      items: [
        {id: "10000000-0000-4000-8000-000000000001", type: 1, name: "Example Bank",
         folderId: "f0000000-0000-4000-8000-000000000003", favorite: true, reprompt: 0,
         notes: "Line one.\nLine two, with ünïcödé and a tab:\there.",
         login: {username: "alex@example.com", password: "correct-horse-battery-staple-1",
                 totp: "JBSWY3DPEHPK3PXP",
                 uris: [{uri: "https://bank.example.com/login", match: null}, {uri: "bank.example.net", match: 1}]},
         fields: [{name: "Member number", value: "12345678", type: 0},
                  {name: "Security answer", value: "Blue whale", type: 1},
                  {name: "Paperless", value: "true", type: 2}],
         passwordHistory: [{lastUsedDate: "2025-01-02T03:04:05.000Z", password: "old-password-1"}]},

        {id: "10000000-0000-4000-8000-000000000002", type: 1, name: "Shared Name",
         folderId: "f0000000-0000-4000-8000-000000000001",
         login: {username: "first", password: "first-password", uris: []}},

        {id: "10000000-0000-4000-8000-000000000003", type: 1, name: "Shared Name", folderId: null,
         login: {username: "second", password: "second-password", uris: []}},

        {id: "10000000-0000-4000-8000-000000000004", type: 2, name: "Recovery Codes",
         folderId: "f0000000-0000-4000-8000-000000000001", secureNote: {type: 0},
         notes: "Codes for the made-up account:\n1111-2222\n3333-4444"},

        {id: "10000000-0000-4000-8000-000000000005", type: 3, name: "Test Card",
         folderId: "f0000000-0000-4000-8000-000000000002",
         card: {cardholderName: "Alex Example", brand: "Visa", number: "4111111111111111",
                expMonth: "12", expYear: "2030", code: "123"}},

        {id: "10000000-0000-4000-8000-000000000006", type: 4, name: "Test Identity", folderId: null,
         identity: {title: "Mx", firstName: "Alex", lastName: "Example", email: "alex@example.com",
                    phone: "555-0100", address1: "1 Example Street", city: "Springfield", state: "OR",
                    postalCode: "97000", country: "US"}},

        {id: "10000000-0000-4000-8000-000000000007", type: 5, name: "Test SSH Key", folderId: null,
         sshKey: {privateKey: $sshPrivate, publicKey: $sshPublic, keyFingerprint: $sshFingerprint}},

        {id: "10000000-0000-4000-8000-000000000008", type: 2, name: "Reprompt Note",
         folderId: "f0000000-0000-4000-8000-000000000004", reprompt: 1, secureNote: {type: 0},
         notes: "Asks for the master password before showing this."},

        {id: "10000000-0000-4000-8000-000000000009", type: 1, name: "Minimal Login", folderId: null, login: {}},

        {id: "10000000-0000-4000-8000-00000000000a", type: 2, name: "Quote \"and\" back\\slash",
         folderId: null, secureNote: {type: 0}, notes: "A name that needs escaping."}
      ]
    }' > "${dir}/vault.json" || fail "could not write the test vault"

    # The attachments: text and binary, the same file name on two items with the same name, names with spaces and
    # non-ASCII letters, a name starting with '.', several on one item, and one large enough to show progress

    local a="${dir}/attachments"
    attachment "${a}/10000000-0000-4000-8000-000000000001" 'statement 2026-01.pdf' 300000 1
    attachment "${a}/10000000-0000-4000-8000-000000000002" 'readme.txt' "The first Shared Name's readme."
    attachment "${a}/10000000-0000-4000-8000-000000000003" 'readme.txt' "The second Shared Name's readme."
    attachment "${a}/10000000-0000-4000-8000-000000000004" 'codes – ñandú.txt' $'1111-2222\n3333-4444\n'
    attachment "${a}/10000000-0000-4000-8000-000000000004" 'scan.png' 2048 2
    attachment "${a}/10000000-0000-4000-8000-000000000004" 'large.bin' 3145728 3
    attachment "${a}/10000000-0000-4000-8000-00000000000a" '.hidden' 'A file whose name starts with a dot.'
    show "Made the test vault in" path "${dir}"
}

# Writes an attachment: the given text, or SIZE bytes made from SEED (the same bytes each time, from AES in counter
# mode over zeros). Args: itemDir fileName text | size seed

attachment() {
    local itemDir="$1" fileName="$2"
    mkdir -p "${itemDir}" || fail
    if (( $# == 4 )); then
        local key; printf -v key '%032x' "$4"
        head -c "$3" /dev/zero | openssl enc -aes-128-ctr -K "${key}" -iv 00000000000000000000000000000000 -nosalt \
            > "${itemDir}/${fileName}" || fail "could not make" literal "${fileName}"
    else
        printf '%s' "$3" > "${itemDir}/${fileName}" || fail
    fi
}

source rayvn.up 'rayvn/core' 'rayvn/prompt' 'rayvn/spinner' 'valt/keys' 'wardn/vault' || exit
main "$@"
