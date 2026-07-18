# sarif.nvim

`sarif.nvim` loads diagnostics from SARIF files and publishes them through Neovim's diagnostic API.
It is useful when you want to inspect static analysis results directly inside the editor.
When the plugin is enabled, it also scans the current working directory for `*.sarif` files and loads them automatically.

The optional [`snacks.nvim`](https://github.com/folke/snacks.nvim) dependency adds an interactive file selector.

```lua
require('sarif').setup()
```

## Installation

### lazy.nvim

```lua
{
  'goropikari/sarif.nvim',
  event = { 'BufReadPost', 'BufNewFile' },
  opts = {},
}
```

## Usage

On startup, the plugin loads any `*.sarif` files in the current working directory.
Open a `*.sarif` file in Neovim and the plugin will load diagnostics from that file.
Use `:SarifDiagnostics on`, `:SarifDiagnostics off`, or `:SarifDiagnostics toggle` to control visibility.

Use `:SarifDiagnostics select` to choose which SARIF files are active. The picker searches recursively below the
current working directory. Select multiple files with `<Tab>` (or another Snacks picker multi-select action), then
press `<Enter>` to confirm. After confirmation, diagnostics are aggregated from the selected files only; an empty
selection clears all SARIF diagnostics. Canceling leaves the current selection unchanged. Saving an active SARIF
file refreshes the complete current selection, while opening an unselected SARIF file does not activate it.

## Sample

```sh
nvim -u dev/init.lua samples/example.sarif
```

`samples/example.sarif` loads diagnostics for `samples/example.lua`.
