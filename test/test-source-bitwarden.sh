#!/usr/bin/env bash

# Tests for the bitwarden backup source (wardn/source-bitwarden, wardn/vault), with valt backup and restore, and the
# wardn backup and restore wrappers, including restoring backups made by earlier versions. The Bitwarden CLI is a
# stand-in (see makeFakeBw), whose vault is a directory: no Bitwarden server is used.

main() {
    init "$@"

    testValtBackupAndRestore
    testRestoreNeedsEmptyVault
    testLookupFindsFolder
    testRestoredItemFolderText
    testServerFromBackup
    testWardnBackupAndRestore
    testWardnRestoresOldBackup
    testWardnRejectsInclude
    testApiKeyNeedsEmail
    testOpenNamesAccount
    testLookupFindsItemWithAttachments
    testWardnRestoresTwice

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    unset VALT_BACKUP_SOURCES WARDN_SERVER_URL BW_CLIENTID BW_CLIENTSECRET WARDN_CLIENT_EMAIL BW_SESSION WARDN_USE_PARENT_SESSION \
          WARDN_INCLUDE_PATH WARDN_INCLUDE_MAX_AGE_DAYS WARDN_BACKUP_DIR WARDN_BACKUP_PREFIX # yours must not be used
    declare -gx rayvnTest_ValtKeyPassphrase='wardn-test-passphrase-12345'
    declare -gx WARDN_DEV_BW_PWD='not-a-real-password' # the stand-in bw accepts anything
    declare -gx rayvnTest_SkipBitwardenCliCheck=1 # no Homebrew or GitHub
    skipKeyPassphraseAdvice=1
    allowWeakKeyPassphrase=1
    declare -g pubFile keyFile
    newValtKeys 'test' "${ makeTempDir; }" pubFile keyFile
    makeFakeBw
}

# Puts a stand-in for the Bitwarden CLI on the PATH. Its vault is FAKE_BW_DIR/state.json ({items, folders}, items
# with attachments: [{id, fileName, size}]), with attachment files in FAKE_BW_DIR/files/, and it logs each command
# to FAKE_BW_DIR/log. Import gives items new ids, as bw does.

makeFakeBw() {
    local bin; bin="${ makeTempDir; }"
    # lint-skip-start (a script)
    cat > "${bin}/bw" << 'EOF'
#!/usr/bin/env bash
d="${FAKE_BW_DIR:?FAKE_BW_DIR not set}"
s="${d}/state.json"
[[ -f ${s} ]] || echo '{"items": [], "folders": []}' > "${s}"
mkdir -p "${d}/files"
echo "$*" >> "${d}/log"
update() { local t; t="$(jq "$@" "${s}")" && printf '%s\n' "${t}" > "${s}"; }
option() { local want="$1"; shift; while (( $# )); do [[ $1 == "${want}" ]] && { echo "$2"; return; }; shift; done; }
case "$1 ${2:-}" in
    "--version "*) echo 2026.1.0 ;;
    "status "*) echo "{\"status\": \"unlocked\"${FAKE_BW_EMAIL:+, \"userEmail\": \"${FAKE_BW_EMAIL}\"}}" ;;
    "config server") echo "$3" > "${d}/server" ;;
    "login "* | "unlock "*) echo 'fake-session' ;;
    "logout "* | "sync "*) : ;;
    "list items") jq '.items' "${s}" ;;
    "export "*) jq '{encrypted: false, folders: .folders, items: [.items[] | del(.attachments)]}' "${s}" ;;
    "get attachment") cp "${d}/files/$3" "$(option --output "$@")" ;;
    "get template") echo '{"type": 1, "name": "", "notes": null, "folderId": null}' ;;
    "import bitwardenjson")
        update --slurpfile v "$3" '.folders += ($v[0].folders // [])
            | .items += [$v[0].items | to_entries[] | .value + {id: "imported-\(.key)", attachments: []}]' ;;
    "create item")
        update --argjson item "$(base64 --decode)" --arg id "created-$RANDOM" '.items += [$item + {id: $id, attachments: []}]' ;;
    "edit item")
        update --arg id "$3" --argjson item "$(base64 --decode)" \
            '.items |= map(if .id == $id then $item + {id: $id, attachments: .attachments} else . end)' ;;
    "create attachment")
        file="$(option --file "$@")"; item="$(option --itemid "$@")"; aid="att-$RANDOM$RANDOM"
        cp "${file}" "${d}/files/${aid}"
        update --arg item "${item}" --arg aid "${aid}" --arg name "${file##*/}" --arg size "$(wc -c < "${file}" | tr -d ' ')" \
            '.items |= map(if .id == $item then .attachments += [{id: $aid, fileName: $name, size: $size}] else . end)' ;;
    *) echo "fake bw: unexpected command: $*" >&2; exit 1 ;;
esac
EOF
    # lint-skip-end
    chmod +x "${bin}/bw" || fail
    PATH="${bin}:${PATH}"
}

# Sets the named var to a new fake vault directory, holding a vault with a folder, an item in it, and an item with two
# attachments; or, with 'empty', an empty vault.

newFakeVault() {
    local -n _nfvRef=$1
    _nfvRef="${ makeTempDir; }"
    mkdir -p "${_nfvRef}/files" || fail
    [[ ${2:-} == empty ]] && { echo '{"items": [], "folders": []}' > "${_nfvRef}/state.json"; return 0; }
    local passwordAttachments='[]'
    [[ ${2:-} == attached ]] && passwordAttachments='[{"id": "a3", "fileName": "hint.txt", "size": "5"}]'
    echo 'hint' > "${_nfvRef}/files/a3"
    echo 'key one' > "${_nfvRef}/files/a1"
    echo 'key two' > "${_nfvRef}/files/a2"
    cat > "${_nfvRef}/state.json" << EOF
{
  "folders": [{"id": "f1", "name": "Recovery"}],
  "items": [
    {"id": "i1", "type": 1, "name": "2FAS export password", "folderId": "f1", "attachments": ${passwordAttachments}},
    {"id": "i2", "type": 2, "name": "backup keys", "folderId": null,
     "attachments": [{"id": "a1", "fileName": "one.key", "size": "8"}, {"id": "a2", "fileName": "two.key", "size": "8"}]}
  ]
}
EOF
}

# Makes a fresh HOME with the sources' settings saved, setting the named var to its path.

newHome() {
    local -n _nhRef=$1
    _nhRef="${ makeTempDir; }"
    mkdir -p "${_nhRef}/Downloads" "${_nhRef}/.config/valt" || fail
    echo '{"valt/2fas": {"passwordItem": "2FAS export password"}}' > "${_nhRef}/.config/valt/sources.json"
}

# Runs a command with HOME and FAKE_BW_DIR as given, in UTC, without a terminal.

runIn() {
    local home="$1" vault="$2"; shift 2
    env HOME="${home}" FAKE_BW_DIR="${vault}" TZ=UTC "$@" < /dev/null
}

theBackup() {
    local -a backups=("$1"/*.valt)
    (( ${#backups[@]} == 1 )) && [[ -f ${backups[0]} ]] || fail "expected one backup in $1: ${backups[*]}"
    echo "${backups[0]}"
}

# Checks that a fake vault has the restored items, the attachments on the right item, and the restore note.

assertRestored() {
    local vault="$1"
    local state="${vault}/state.json"
    assertEqual '2FAS export password' "${ jq -r '.items[] | select(.type == 1) | .name' "${state}"; }"
    assertEqual 'f1' "${ jq -r '.items[] | select(.name == "2FAS export password") | .folderId' "${state}"; }"
    assertEqual 'Recovery' "${ jq -r '.folders[0].name' "${state}"; }"
    local keys; keys="${ jq -c '.items[] | select(.name == "backup keys")' "${state}"; }"
    [[ -n ${keys} ]] || fail "the item with attachments must be restored, with its name unprefixed: ${ cat "${state}"; }"
    assertEqual 'one.key two.key' "${ jq -r '[.attachments[].fileName] | sort | join(" ")' <<< "${keys}"; }"
    local aid; aid="${ jq -r '.attachments[] | select(.fileName == "one.key") | .id' <<< "${keys}"; }"
    assertEqual 'key one' "${ cat "${vault}/files/${aid}"; }"
    [[ -n ${ jq -r '.items[] | select(.name == "🔥 Restored Vault") | .id' "${state}"; } ]] || fail "the restore note must be added"
}

testValtBackupAndRestore() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    local output; output="${ runIn "${home}" "${vault}" valt backup wardn/bitwarden -i "${keyFile}" -o "${dir}" 2>&1; }" ||
        fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "The vault at https://vault.bitwarden.com will be backed up, with its attachments." "${output}"
    assertContains "Bitwarden vault: 2 items, 2 attachments" "${output}"
    assertInFile 'config server https://vault.bitwarden.com' "${vault}/log"
    assertEqual 'logout' "${ tail -n 1 "${vault}/log"; }" "closing must log out, after the export"
    assertEqual 1 "${ grep -c '^list items$' "${vault}/log"; }" "the items listed for Size are used again to export"
    local backup; backup="${ theBackup "${dir}"; }"

    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    output="${ runIn "${home}" "${target}" valt restore "${backup}" -i "${keyFile}" -o "${dir}/out" 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "The vault at https://vault.bitwarden.com is empty, so the backup will be restored into it." "${output}"
    assertContains "Bitwarden vault: 2 items, 1 folder, 2 attachments" "${output}"
    assertContains $' ✔\n\n  • Prepared 1 item for attachments\n  • Uploaded 2 attachments\n' "${output}" \
        "the steps as bullets, without their check marks"
    assertContains "A note named '🔥 Restored Vault' was added" "${output}"
    assertRestored "${target}"
    assertEqual 'logout' "${ tail -n 1 "${target}/log"; }" "closing must log out, after the restore"
    [[ ${ jq -r '.items[] | select(.name == "🔥 Restored Vault") | .notes' "${target}/state.json"; } == *"${backup##*/}"* ]] ||
        fail "the restore note must name the backup"
}

testRestoreNeedsEmptyVault() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    runIn "${home}" "${vault}" valt backup wardn/bitwarden -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 || fail "backup failed"
    mkdir "${dir}/out" || fail
    local output
    output="${ runIn "${home}" "${vault}" valt restore "${ theBackup "${dir}"; }" -i "${keyFile}" -o "${dir}/out" 2>&1; }" &&
        fail "restoring into a vault that is not empty must fail"
    assertContains "the vault is not empty" "${ stripAnsi "${output}"; }"
    assertEqual 2 "${ jq '.items | length' "${vault}/state.json"; }" "nothing must be imported"
}

# The 2fas source's password item is found in the restored vault

testLookupFindsFolder() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    local output
    output="${ runIn "${home}" "${vault}" valt backup wardn/bitwarden 2fas -y -i "${keyFile}" -o "${dir}" 2>&1; }" ||
        fail "${output}"
    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    output="${ runIn "${home}" "${target}" valt restore "${ theBackup "${dir}"; }" -i "${keyFile}" -o "${dir}/out" 2>&1; }" ||
        fail "${output}"
    assertContains "'2FAS export password': in the restored vault, in the folder Recovery" "${ stripAnsi "${output}"; }"
}

# Where a restored item is, as a lookup says it: an item in no folder is just in the restored vault

testRestoredItemFolderText() {
    declare -gA _vaultItemFolders=(['loose']='' ['filed']='Recovery' ['both']=$'Recovery\n' ['two']=$'Recovery\nOld')
    assertEqual 'in the restored vault' "${ restoredVaultItemFolder loose; }"
    assertEqual 'in the restored vault, in the folder Recovery' "${ restoredVaultItemFolder filed; }"
    assertEqual 'in the restored vault, in the folder Recovery, and not in a folder' "${ restoredVaultItemFolder both; }"
    assertEqual 'in the restored vault, in the folders Recovery, Old' "${ restoredVaultItemFolder two; }"
    restoredVaultItemFolder missing > /dev/null && fail "an item not in the vault must not be found"
    declare -gA _vaultItemFolders=()
}

# A backup records its server, which a restore uses unless WARDN_SERVER_URL says otherwise

testServerFromBackup() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    runIn "${home}" "${vault}" env WARDN_SERVER_URL=https://vault.bitwarden.eu \
        valt backup wardn/bitwarden -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 || fail "backup failed"
    assertEqual 'https://vault.bitwarden.eu' "${ cat "${vault}/server"; }"
    local backup; backup="${ theBackup "${dir}"; }"

    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    runIn "${home}" "${target}" valt restore "${backup}" -i "${keyFile}" -o "${dir}/out" > /dev/null 2>&1 || fail "restore failed"
    assertEqual 'https://vault.bitwarden.eu' "${ cat "${target}/server"; }"

    local other; newFakeVault other empty
    mkdir "${dir}/out2" || fail
    runIn "${home}" "${other}" env WARDN_SERVER_URL=https://bw.example.com \
        valt restore "${backup}" -i "${keyFile}" -o "${dir}/out2" > /dev/null 2>&1 || fail "restore failed"
    assertEqual 'https://bw.example.com' "${ cat "${other}/server"; }"
}

# wardn backup makes a valt backup of the vault, and wardn restore restores it

testWardnBackupAndRestore() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    local output
    output="${ runIn "${home}" "${vault}" env WARDN_USE_PARENT_SESSION=1 BW_SESSION=fake-session \
        wardn backup -i "${keyFile}" -b "${dir}" -p test 2>&1; }" || fail "${output}"
    assertContains "Vault backed up to" "${ stripAnsi "${output}"; }"
    local backup; backup="${ theBackup "${dir}"; }"
    [[ ${backup##*/} == test-backup-* ]] || fail "the backup's name must have the prefix: ${backup##*/}"

    local target; newFakeVault target empty
    output="${ runIn "${home}" "${target}" env WARDN_USE_PARENT_SESSION=1 BW_SESSION=fake-session \
        wardn restore "${backup}" -i "${keyFile}" 2>&1; }" || fail "${output}"
    assertRestored "${target}"
    [[ ! -s ${target}/log ]] || ! grep -q '^logout' "${target}/log" || fail "a parent session must not be logged out"
}

# A backup made by wardn 0.2 (a wardn vault backup) is still restored

testWardnRestoresOldBackup() {
    local home; newHome home
    local source; newFakeVault source
    local export; export="${ makeTempDir; }"
    ( export FAKE_BW_DIR="${source}"; local items attachments
      exportVault "${export}" items attachments ) > /dev/null 2>&1 || fail "could not export the fake vault"
    mkdir "${export}/included" || fail # a file it includes, as --include put them
    echo 'tokens' > "${export}/included/tokens.age"
    echo 'Import these tokens in the app.' > "${export}/included/tokens.age.note"
    local dir; dir="${ makeTempDir; }"
    local backup; backup="${ newVaultBackup -i "${keyFile}" -R "${pubFile}" -n old -o "${dir}" "${export}" 2> /dev/null; }" ||
        fail "could not make an old backup"

    local target; newFakeVault target empty
    local output
    output="${ runIn "${home}" "${target}" env WARDN_USE_PARENT_SESSION=1 BW_SESSION=fake-session \
        wardn restore "${backup}" -i "${keyFile}" 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "Restore completed." "${output}"
    assertRestored "${target}"
    assertContains "Included Files Found" "${output}"
    assertContains "Import these tokens in the app." "${output}"
    assertFile "${backup%.valt}-included/tokens.age"
}

# An API key (BW_CLIENTID) needs WARDN_CLIENT_EMAIL too, checked before logging in

testApiKeyNeedsEmail() {
    local home; newHome home
    local vault; newFakeVault vault
    local output
    output="${ runIn "${home}" "${vault}" env BW_CLIENTID=user.fake BW_CLIENTSECRET=fake \
        valt backup wardn/bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" && fail "it must fail without WARDN_CLIENT_EMAIL"
    assertContains "BW_CLIENTID is set, so WARDN_CLIENT_EMAIL must be set to the email address for the account" \
        "${ stripAnsi "${output}"; }"
    assertNotInFile 'login' "${vault}/log"
}

# Open names the vault's account: with an API key, WARDN_CLIENT_EMAIL; else the email bw status gives after logging
# in; and when neither is known, just the vault

testOpenNamesAccount() {
    local home; newHome home
    local vault; newFakeVault vault
    local output
    output="${ runIn "${home}" "${vault}" env BW_CLIENTID=user.fake BW_CLIENTSECRET=fake WARDN_CLIENT_EMAIL=alex@example.com \
        valt backup wardn/bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" || fail "${output}"
    assertContains "The alex@example.com vault at https://vault.bitwarden.com will be backed up" "${ stripAnsi "${output}"; }"

    output="${ runIn "${home}" "${vault}" env FAKE_BW_EMAIL=bob@example.com \
        valt backup wardn/bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" || fail "${output}"
    assertContains "The bob@example.com vault at https://vault.bitwarden.com will be backed up" "${ stripAnsi "${output}"; }"

    output="${ runIn "${home}" "${vault}" valt backup wardn/bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" ||
        fail "${output}"
    assertContains "The vault at https://vault.bitwarden.com will be backed up" "${ stripAnsi "${output}"; }"
}

testWardnRejectsInclude() {
    local home; newHome home
    local vault; newFakeVault vault
    local output
    output="${ runIn "${home}" "${vault}" wardn backup -i "${keyFile}" -b "${ makeTempDir; }" --include x 2>&1; }" &&
        fail "--include must fail"
    assertContains "--include is no longer used" "${ stripAnsi "${output}"; }"
}

# The 2fas source's password item is found even when it has an attachment (and so was renamed after the import)

testLookupFindsItemWithAttachments() {
    local home; newHome home
    local vault; newFakeVault vault attached
    local dir; dir="${ makeTempDir; }"
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    runIn "${home}" "${vault}" valt backup wardn/bitwarden 2fas -y -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 ||
        fail "backup failed"
    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    local output
    output="${ runIn "${home}" "${target}" valt restore "${ theBackup "${dir}"; }" -i "${keyFile}" -o "${dir}/out" 2>&1; }" ||
        fail "${output}"
    assertContains "'2FAS export password': in the restored vault, in the folder Recovery" "${ stripAnsi "${output}"; }"
}

# A backup with other sources can be restored again (into another vault): its files go into a new directory. Without
# a parent session, wardn logs in, and out.

testWardnRestoresTwice() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    local output
    output="${ runIn "${home}" "${vault}" env VALT_BACKUP_SOURCES=2fas wardn backup -y -i "${keyFile}" -b "${dir}" 2>&1; }" ||
        fail "${output}"
    local backup; backup="${ theBackup "${dir}"; }"
    local first second
    newFakeVault first empty
    newFakeVault second empty
    output="${ runIn "${home}" "${first}" wardn restore "${backup}" -i "${keyFile}" 2>&1; }" || fail "${output}"
    output="${ runIn "${home}" "${second}" wardn restore "${backup}" -i "${keyFile}" 2>&1; }" || fail "${output}"
    assertRestored "${second}"
    assertEqual 'logout' "${ tail -n 1 "${second}/log"; }"
    assertFile "${backup%.valt}-restored/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
    assertFile "${backup%.valt}-restored-2/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
}

source rayvn.up 'rayvn/test' 'valt/keys' 'wardn/backup' 'wardn/vault'
main "$@"
