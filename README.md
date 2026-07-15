# sarif.nvim

`sarif.nvim` loads diagnostics from SARIF files and publishes them through Neovim's diagnostic API.
It is useful when you want to inspect static analysis results directly inside the editor.
When the plugin is enabled, it also scans the current working directory for `*.sarif` files and loads them automatically.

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

## Sample

```sh
nvim -u dev/init.lua samples/example.sarif
```

`samples/example.sarif` loads diagnostics for `samples/example.lua`.
