---
layout: default
title: "wardn/source-bitwarden"
parent: API Reference
nav_order: 1
---

# wardn/source-bitwarden

The bitwarden backup source for valt: a Bitwarden vault, with its attachments.

## Functions

| | |
|---|---|
| [**sourceBitwardenDescribe**](#sourcebitwardendescribe) | The bitwarden source's Describe hook: what it backs up. |
| [**sourceBitwardenSettings**](#sourcebitwardensettings) | The bitwarden source's Settings hook: none (the server is WARDN_SERVER_URL, else the default). |
| [**sourceBitwardenOpen**](#sourcebitwardenopen) | The bitwarden source's Open hook. |
| [**sourceBitwardenSize**](#sourcebitwardensize) | The bitwarden source's Size hook: the megabytes the vault's export needs. |
| [**sourceBitwardenCollect**](#sourcebitwardencollect) | The bitwarden source's Collect hook. |
| [**sourceBitwardenRestore**](#sourcebitwardenrestore) | The bitwarden source's Restore hook. |
| [**sourceBitwardenNote**](#sourcebitwardennote) | The bitwarden source's Note hook: where the restore's note is, and that logging in again may be needed. |
| [**sourceBitwardenLookup**](#sourcebitwardenlookup) | The bitwarden source's Lookup hook: for a vault-item, where the item of that name is in the restored vault. |
| [**sourceBitwardenClose**](#sourcebitwardenclose) | The bitwarden source's Close hook: logs out of the vault, unless it used a parent session. |
{: .list-table}

### sourceBitwardenDescribe()

The bitwarden source's Describe hook: what it backs up.

### sourceBitwardenSettings()

The bitwarden source's Settings hook: none (the server is WARDN_SERVER_URL, else the default).

### sourceBitwardenOpen()

The bitwarden source's Open hook: logs in to and unlocks the vault; on restore, on the server the backup came from,
and checks that the vault is empty. Then says which vault it will export, or restore into: by its account's email
address, if known (see vaultEmail).


*args*

| | |
|---|---|
| `mode` *(string)* | backup or restore. |
| `[part]` *(dir)* | Its part of the backup, on restore. |
{: .args-table}

### sourceBitwardenSize()

The bitwarden source's Size hook: the megabytes the vault's export needs.

### sourceBitwardenCollect()

The bitwarden source's Collect hook: exports the vault and its attachments, showing each step and how far it has
got (see sourceProgress), and records how many and the server.


*args*

| | |
|---|---|
| `dir` *(dir)* | Where to put its data. |
{: .args-table}

### sourceBitwardenRestore()

The bitwarden source's Restore hook: imports the vault's items and folders, and uploads its attachments, showing
each step and how far it has got (see sourceProgress).


*args*

| | |
|---|---|
| `part` *(dir)* | Its part of the backup. |
{: .args-table}

### sourceBitwardenNote()

The bitwarden source's Note hook: where the restore's note is, and that logging in again may be needed.


*args*

| | |
|---|---|
| `part` *(dir)* | Its part of the backup. |
{: .args-table}

### sourceBitwardenLookup()

The bitwarden source's Lookup hook: for a vault-item, where the item of that name is in the restored vault.


*args*

| | |
|---|---|
| `kind` *(string)* | What is looked up, e.g. vault-item. |
| `value` *(string)* | Its name. |
{: .args-table}

### sourceBitwardenClose()

The bitwarden source's Close hook: logs out of the vault, unless it used a parent session.


*args*

| | |
|---|---|
| `mode` *(string)* | backup or restore. |
{: .args-table}
