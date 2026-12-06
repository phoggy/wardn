---
layout: default
title: "wardn/vault"
parent: API Reference
nav_order: 2
---

# wardn/vault

Bitwarden vaults, with the Bitwarden CLI: logging in, exporting with attachments, and restoring.

## Functions

| | |
|---|---|
| [**useParentVaultSession**](#useparentvaultsession) | Succeeds, and remembers it, if WARDN_USE_PARENT_SESSION is set and the BW_SESSION it gives is unlocked. |
| [**usingParentVaultSession**](#usingparentvaultsession) | Succeeds if useParentVaultSession found a parent session to use. |
| [**checkBitwardenCli**](#checkbitwardencli) | Check that the Bitwarden CLI is installed and up to date, without upgrading to a release less than 14 days old (a supply chain precaution). |
| [**openVault**](#openvault) | Log in to and unlock a Bitwarden vault, then sync it, unless a parent session is used (see useParentVaultSession). |
| [**logoutFromVault**](#logoutfromvault) | Log out of the vault, if logged in by openVault (not with a parent session). |
| [**vaultExportSizeMb**](#vaultexportsizemb) | Outputs the megabytes of secure temp storage an export of the unlocked vault needs (see exportVault). |
| [**exportVault**](#exportvault) | Export the unlocked vault into a directory. |
| [**downloadVaultAttachments**](#downloadvaultattachments) | Download the attachments of vault items into a directory, as DIR/ITEM_ID/FILE_NAME. |
| [**assertVaultEmpty**](#assertvaultempty) | Fail unless the unlocked vault is empty (no items or folders) and not an organization's, saying how to empty it. |
| [**restoreVault**](#restorevault) | Restore an exported vault (see exportVault) into the unlocked, empty vault. |
| [**restoredVaultItemFolder**](#restoredvaultitemfolder) | Outputs where an item named NAME is in the vault last restored (see restoreVault). |
| [**restoreNoteName**](#restorenotename) | Outputs the name of the note restoreVault adds to the vault. |
| [**vaultEmail**](#vaultemail) | Outputs the email address of the account whose vault openVault (or useParentVaultSession) opened, or nothing if that is not known. |
{: .list-table}

### useParentVaultSession()

Succeeds, and remembers it, if WARDN_USE_PARENT_SESSION is set and the BW_SESSION it gives is unlocked: then the
vault is not logged in to, nor out of.

### usingParentVaultSession()

Succeeds if useParentVaultSession found a parent session to use.

### checkBitwardenCli()

Check that the Bitwarden CLI is installed and up to date, without upgrading to a release less than 14 days old (a
supply chain precaution). Stops if it is out of date. Checks once per run.


*env vars*

| | |
|---|---|
| `rayvnTest_SkipBitwardenCliCheck` | Test hook: when set, only checks that bw is installed (no Homebrew or GitHub). |
{: .args-table}

### openVault()

Log in to and unlock a Bitwarden vault, then sync it, unless a parent session is used (see useParentVaultSession).
With BW_CLIENTID and BW_CLIENTSECRET set (an API key), only the master password is asked for; with
WARDN_DEV_BW_PWD set (for development), nothing is. An API key also needs WARDN_CLIENT_EMAIL, the email address of
its account (which the key does not say), to show which vault is unlocked. Shows the server it unlocks the vault at.
Remembers the account's email address, for vaultEmail (after a login with credentials, from bw status).


*args*

| | |
|---|---|
| `serverUrl` *(string)* | The Bitwarden server, e.g. https://vault.bitwarden.com. |
{: .args-table}

### logoutFromVault()

Log out of the vault, if logged in by openVault (not with a parent session).


*args*

| | |
|---|---|
| `[mode]` *(string)* | 'show' to show it, or 'force' to log out of any session, even one not opened here. |
{: .args-table}

### vaultExportSizeMb()

Outputs the megabytes of secure temp storage an export of the unlocked vault needs (see exportVault): about the size
of its items, and their attachments, with room to spare. Keeps the list of items for the next exportVault, since
each bw command takes a few seconds to start.

### exportVault()

Export the unlocked vault into a directory: vault.json (bw's JSON export, unencrypted, so the directory must be in
secure temp storage), and each attachment as attachments/ITEM_ID/FILE_NAME, the layout restoreVault needs. Not
bw's zip export: bw 2026.10.1 (at least) names attachment folders after items rather than their ids, and changes
the file names. Attachments of items in organizations are not exported. Warns if some could not be downloaded.
Uses the items vaultExportSizeMb listed, if it was called since the last export, rather than listing them again.


*usage*

`exportVault [-p FUNCTION] dir itemsCountRef attachmentsCountRef`
{: .usage-signature}

| | |
|---|---|
| `-p FUNCTION` | Instead of a spinner, call FUNCTION with each step, and how far it has got, e.g. "downloading attachments 3 of 12" (as the bitwarden source passes sourceProgress, since valt shows the spinner for its Collect, holding back the output). |
| `dir` *(dir)* | The directory. |
| `itemsCountRef` *(intRef)* | Set to the number of items exported. |
| `attachmentsCountRef` *(intRef)* | Set to the number of attachments exported. |
{: .usage-table}

### downloadVaultAttachments()

Download the attachments of vault items into a directory, as DIR/ITEM_ID/FILE_NAME: the layout that restore
expects, with the original file names. Only items that 'bw export' includes are downloaded: those not in an
organization or in the trash. An attachment that cannot be downloaded is skipped and not counted, so that a count
lower than expected can be warned about. A second attachment with the same name in an item gets a _2 (_3, ...)
suffix before its extension. The vault must be unlocked. Given exportVault's -p, shows how many it has downloaded.


*args*

| | |
|---|---|
| `itemsStrRef` *(stringRef)* | Name of var holding the items, as output by 'bw list items'. |
| `dir` *(dir)* | The existing directory to download into. |
| `countRef` *(intRef)* | Name of var to receive the number of attachments downloaded. |
{: .args-table}

### assertVaultEmpty()

Fail unless the unlocked vault is empty (no items or folders) and not an organization's, saying how to empty it.


*args*

| | |
|---|---|
| `serverUrl` *(string)* | The Bitwarden server, for the advice. |
{: .args-table}

### restoreVault()

Restore an exported vault (see exportVault) into the unlocked, empty vault: import its items and folders, then
upload each attachment to its item, then add a note saying what was restored, from where.

Importing gives the items new ids, so to attach the attachments the old ids are mapped to the new ones: each item
with attachments has its name prefixed with its index (e.g. "<wardn-12> ") before the import, and is found by it
and renamed afterwards. Only items with attachments are, since each bw command takes a few seconds to start.
Restoring the original creation and revision dates would mean editing every item, and an edit with any of them
fails (https://github.com/bitwarden/clients/issues/13429).


*usage*

`restoreVault [-p FUNCTION] dir source itemsRef foldersRef attachmentsRef`
{: .usage-signature}

| | |
|---|---|
| `-p FUNCTION` | Instead of spinners and progress lines, call FUNCTION with each step, and how far it has got, e.g. "uploading attachments 3 of 12", and output a plain line for each step done (as the bitwarden source passes sourceProgress, since valt shows the spinner for its Restore, holding back the output). |
| `dir` *(dir)* | The exported vault: vault.json and attachments/. Its import file is written here too. |
| `source` *(string)* | Where it came from, for the note, e.g. the backup's file name. |
| `itemsRef` *(intRef)* | Set to the number of items restored. |
| `foldersRef` *(intRef)* | Set to the number of folders restored. |
| `attachmentsRef` *(intRef)* | Set to the number of attachments uploaded. |
{: .usage-table}

### restoredVaultItemFolder()

Outputs where an item named NAME is in the vault last restored (see restoreVault): 'in the restored vault', and the
folder it is in, if any, e.g. 'in the restored vault, in the folder Recovery'. Returns 1 if it has no item of that
name. Shows no secret: only names.


*args*

| | |
|---|---|
| `name` *(string)* | The item's name. |
{: .args-table}

### restoreNoteName()

Outputs the name of the note restoreVault adds to the vault.

### vaultEmail()

Outputs the email address of the account whose vault openVault (or useParentVaultSession) opened, or nothing if
that is not known.
