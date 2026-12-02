# DexReader

**Dex Reader v2** — A lightweight Lua script inspection and analysis tool with a built-in graphical interface.

## Overview

DexReader is a Roblox Lua inspection utility inspired by Dex++ and Function Dumper.

It provides an interface for browsing runtime objects, inspecting script metadata, analyzing functions, and exporting available information.

## Features

- **Script Explorer** — Browse Lua scripts and source containers.
- **Function Inspector** — Inspect function names, parameters, line information, upvalues, and constants.
- **Remote Explorer** — Browse RemoteEvents, RemoteFunctions, and UnreliableRemoteEvents.
- **Module Explorer** — Browse loaded modules.
- **Nil Instance Explorer** — Inspect available unparented instances.
- **Decompile** — Retrieve script source when supported by the environment.
- **Name Inspector** — View object names, classes, paths, parents, and children.
- **Copy & Export** — Copy output, copy Lua paths, and save results to files.
- **Bulk Export** — Export multiple available scripts.
- **Search** — Filter object lists and output content.
- **GC Cache** — Cache and refresh function indexes.
- **Settings Persistence** — Save interface preferences in JSON format.
- **Resizable Experience** — Draggable window and adjustable UI scaling.

## Interface

The interface includes five main tabs:

| Tab | Description |
|---|---|
| Script | Browse script containers |
| Func | Inspect discovered functions |
| Remote | Browse remote objects |
| Module | Browse loaded modules |
| Nil | Browse unparented instances |

## Requirements

DexReader relies on environment-provided APIs for certain features.

Optional capabilities include:

- `getgc` / `get_gc_objects`
- `debug.getinfo` / `getinfo`
- `debug.getupvalues` / `getupvalues`
- `debug.getconstants` / `getconstants`
- `decompile`
- `getloadedmodules`
- `getnilinstances`
- `writefile`, `readfile`, `makefolder`, `isfolder`
- `setclipboard` / `toclipboard`

**Note:** Feature availability depends on the execution environment. Unsupported APIs may cause individual features to be unavailable.

## Configuration

Settings are stored in:

`DexReaderSettings.json`

Exported files are saved in the configurable `DexReader` folder.

## Repository

Source code:

[DexReader.lua](DexReader.lua)

## Disclaimer

This project is intended for educational purposes, Lua development, and authorized testing.

Only inspect scripts and environments that you own or have permission to analyze. Respect platform rules and intellectual property.

## License

No license has been specified yet. All rights are reserved by the author unless otherwise stated.

---

**DexReader v2**  
Developed by **x7nqv2**.
