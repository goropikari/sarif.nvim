# sarif.nvim

`sarif.nvim` loads diagnostics from SARIF files and publishes them through Neovim's diagnostic API.
It is useful when you want to inspect static analysis results directly inside the editor.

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

Open a `*.sarif` file in Neovim and the plugin will load diagnostics from that file.
You can also run `:LoadSarif` on the current buffer, or pass a SARIF file path to load it manually.

## Sample

```sh
nvim -u dev/init.lua samples/example.sarif
```

`samples/example.sarif` loads diagnostics for `samples/example.lua`.
