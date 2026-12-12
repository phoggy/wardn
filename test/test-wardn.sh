#!/usr/bin/env bash

# wardn is now part of valt: it shows the valt command that does what a wardn command did, and fails.

main() {
    init "$@"

    testBackupShowsValtBackup
    testBackupNamesOtherSourcesOnce
    testRestoreShowsValtRestore
    testLoginIgnoresApiKey
    testRenamedVariablesAreNamed
    testHelpSucceeds

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done
}

# Runs wardn without the wardn and valt variables of this environment, setting the named var to its exit status and
# output, as 'STATUS|OUTPUT'. Args: resultVarName [NAME=VALUE...] -- wardnArgs...
_wardn() {
    local -n _wardnResultRef=$1; shift
    local -a vars=()
    while [[ $1 != -- ]]; do vars+=("$1"); shift; done
    shift
    local output status
    output="${ env -u WARDN_BACKUP_DIR -u WARDN_BACKUP_PREFIX -u WARDN_CLIENT_EMAIL -u WARDN_SERVER_URL \
        -u VALT_BACKUP_SOURCES "${vars[@]}" wardn "$@" 2>&1; }"
    status=$?
    _wardnResultRef="${status}|${output}"
}

testBackupShowsValtBackup() {
    local result
    _wardn result -- backup -i /keys/alex.key -r age1xyz -R /keys/bob.pub --no-self -b '/backups/my dir' -p alex \
        -z UTC -y
    assertNotEqual 0 "${result%%|*}" "wardn must fail, since it did not back up"
    assertContains "valt backup bitwarden -i /keys/alex.key -r age1xyz -R /keys/bob.pub --no-self -o /backups/my\\ dir -n alex-backup -z UTC -y" \
        "${result}" "it must show the matching valt command"
}

testBackupNamesOtherSourcesOnce() {
    local result
    _wardn result VALT_BACKUP_SOURCES='2fas wardn/bitwarden' -- backup -u https://vault.bitwarden.eu
    assertContains 'valt backup bitwarden 2fas' "${result}" "it must name the vault once, then the other sources"
    assertContains 'answer https://vault.bitwarden.eu' "${result}" "it must say which server to give valt"
}

testRestoreShowsValtRestore() {
    local result
    _wardn result -- restore /backups/alex.valt -i /keys/alex.key -u https://vault.bitwarden.eu
    assertNotEqual 0 "${result%%|*}" "wardn must fail, since it did not restore"
    assertContains 'VALT_BITWARDEN_SERVER=https://vault.bitwarden.eu valt restore /backups/alex.valt -i /keys/alex.key' \
        "${result}" "it must show the matching valt command"
    assertContains 'github:phoggy/wardn/v0.3.2#restore' "${result}" "it must say how to restore an old backup"
}

testLoginIgnoresApiKey() {
    local result
    _wardn result -- backup -l
    assertContains 'env -u BW_CLIENTID -u BW_CLIENTSECRET -u BW_SESSION valt backup bitwarden' "${result}" \
        "--login must run valt without the API key"
}

testRenamedVariablesAreNamed() {
    local result
    _wardn result WARDN_BACKUP_DIR=/backups WARDN_CLIENT_EMAIL=alex@example.com -- backup
    assertContains 'WARDN_BACKUP_DIR is now VALT_BACKUP_DIR' "${result}" "it must name the new backup dir variable"
    assertContains 'WARDN_CLIENT_EMAIL is now VALT_BITWARDEN_EMAIL' "${result}" "it must name the new email variable"
}

testHelpSucceeds() {
    local result
    _wardn result -- --help
    assertEqual 0 "${result%%|*}" "--help must succeed"
    assertContains 'wardn is now part of valt' "${result}" "--help must say wardn is now part of valt"
}

source rayvn.up 'rayvn/test'
main "$@"
