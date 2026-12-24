# component.py: component declarations

[component.py](../scripts/component.py) reads the entities of VHDL files and writes their component
declarations in a package. It is a Python 3 script without other module, run by hand and not by
FuseSoC.

## Table of Contents

1. [Example](#example)
2. [Arguments](#arguments)
3. [Rules](#rules)

## Example

```bash
cd hdl
python3 <asylum-utils-generators>/scripts/component.py timer_pkg --vhdl_path .
```

The declarations go between two marks of `timer_pkg.vhd`. The script replaces the text between them
at each run, and keeps the rest of the package:

```vhdl
-- [COMPONENT_INSERT][BEGIN]
component sbi_timer is
  -- ports of the entity
end component sbi_timer;

-- [COMPONENT_INSERT][END]
```

`make component` of [asylum-project](https://github.com/deuskane/asylum-project) updates the
packages of all the IPs.

## Arguments

| Argument | Default | Description |
|----------|---------|-------------|
| `package_name` | mandatory | Name of the package. The file is `<package_name>.vhd` |
| `path`, `--vhdl_path` | current directory | VHDL file, or directory (without its sub-directories). `--vhdl_path` can be repeated |
| `--package_path` | first source path | Directory of the package, or its `.vhd` file. Mandatory when the first source path is a file |
| `--file_filter` | none | Name, pattern (`"ft_*"`) or regular expression of the files to read |
| `-a`, `--append` | off | Keeps the present declarations and adds only the new components |

## Rules

- If the package does not exist, the script creates it.
- If the package has no marks, the script adds them before its `end <package_name>;`. With
  `end package <package_name>;`, it writes nothing and gives no message: add the marks by hand.
- An entity is found when it ends with `end <name>;` or `end entity <name>;`.
