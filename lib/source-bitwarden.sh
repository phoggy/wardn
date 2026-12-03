#!/usr/bin/env bash

# The bitwarden backup source (see Backup sources in valt/source): a Bitwarden vault, with its attachments, exported
# with the Bitwarden CLI during each backup, and restored into an empty vault. A live source.
#
# The server is https://vault.bitwarden.com, or WARDN_SERVER_URL; a restore uses the server the backup was made from,
# unless WARDN_SERVER_URL is set (wardn's -u sets it). Its Lookup finds where a vault item another source's setting
# names (kind vault-item) is in the restored vault.
# Use via: valt backup wardn/bitwarden, or wardn backup

# ◇ The bitwarden source's Describe hook: what it backs up.

sourceBitwardenDescribe() {
    echo "Bitwarden vault"
}

# ◇ The bitwarden source's Settings hook: none (the server is WARDN_SERVER_URL, else the default).

sourceBitwardenSettings() {
    :
}

# ◇ The bitwarden source's Open hook: logs in to and unlocks the vault; on restore, on the server the backup came from,
#   and checks that the vault is empty. Then says which vault it will export, or restore into: by its account's email
#   address, if known (see vaultEmail).
#
# · ARGS
#
#   mode (string)  backup or restore.
#   [part] (dir)   Its part of the backup, on restore.

sourceBitwardenOpen() {
    local mode="$1"
    usingParentVaultSession || useParentVaultSession || checkBitwardenCli
    local server; server="${ _bitwardenServer "${mode}"; }"
    if [[ ${mode} == restore ]]; then
        [[ -n ${WARDN_SERVER_URL:-} ]] || show "Restoring to" url "${server}" glue \
            ", the Bitwarden server the backup was made from (set WARDN_SERVER_URL, or use wardn -u, for another)."
    fi
    openVault "${server}"
    local email; email="${ vaultEmail; }"
    local -a vault=("The vault at") # or, if its account's email is known, "The EMAIL vault at"
    [[ -n ${email} ]] && vault=("The" bold literal "${email}" "vault at")
    if [[ ${mode} == restore ]]; then
        assertVaultEmpty "${server}"
        show "${vault[@]}" url "${server}" "is empty, so the backup will be restored into it."
    else
        show "${vault[@]}" url "${server}" "will be backed up, with its attachments."
    fi
    return 0
}

# ◇ The bitwarden source's Size hook: the megabytes the vault's export needs.

sourceBitwardenSize() {
    vaultExportSizeMb
}

# ◇ The bitwarden source's Collect hook: exports the vault and its attachments, showing each step and how far it has
#   got (see sourceProgress), and records how many and the server.
#
# · ARGS
#
#   dir (dir)  Where to put its data.

sourceBitwardenCollect() {
    local dir="$1" items attachments
    exportVault -p sourceProgress "${dir}" items attachments # valt shows the spinner
    sourceEntry -n items "${items}"
    sourceEntry -n attachments "${attachments}"
    sourceEntry server "${ _bitwardenServer backup; }"
    sourceSummary "${ plural "${items}" item; }, ${ plural "${attachments}" attachment; }"
}

# ◇ The bitwarden source's Restore hook: imports the vault's items and folders, and uploads its attachments, showing
#   each step and how far it has got (see sourceProgress).
#
# · ARGS
#
#   part (dir)  Its part of the backup.

sourceBitwardenRestore() {
    local part="$1" items folders attachments
    restoreVault -p sourceProgress "${part}" "${ sourceBackupName; }" items folders attachments # valt shows the spinner
    local summary; summary="${ plural "${items}" item; }, ${ plural "${folders}" folder; }"
    summary+=", ${ plural "${attachments}" attachment; }, to ${ _bitwardenServer restore; }"
    sourceSummary "${summary}"
}

# ◇ The bitwarden source's Note hook: where the restore's note is, and that logging in again may be needed.
#
# · ARGS
#
#   part (dir)  Its part of the backup.

sourceBitwardenNote() {
    echo "A note named '${ restoreNoteName; }' was added to the vault, with details of the restore."
    show "You" italic "may" "need to log out and in again to see all the restored items and attachments."
}

# ◇ The bitwarden source's Lookup hook: for a vault-item, where the item of that name is in the restored vault.
#
# · ARGS
#
#   kind (string)   What is looked up, e.g. vault-item.
#   value (string)  Its name.

sourceBitwardenLookup() {
    [[ $1 == vault-item ]] || return 1
    restoredVaultItemFolder "$2"
}

# ◇ The bitwarden source's Close hook: logs out of the vault, unless it used a parent session.
#
# · ARGS
#
#   mode (string)  backup or restore.

sourceBitwardenClose() {
    logoutFromVault show
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'wardn/source-bitwarden' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_wardn_source-bitwarden() {
    require 'valt/source' 'wardn/vault'
    declare -gr _bitwardenDefaultServer='https://vault.bitwarden.com'
}

# Outputs the server: WARDN_SERVER_URL, else on restore the one the backup was made from, else the default. Args: mode

_bitwardenServer() {
    if [[ -n ${WARDN_SERVER_URL:-} ]]; then
        echo "${WARDN_SERVER_URL}"
    elif [[ $1 == restore ]]; then
        sourceEntryValue server # every backup this source makes records it
    else
        echo "${_bitwardenDefaultServer}"
    fi
}
