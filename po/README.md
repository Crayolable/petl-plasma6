# Translations

The Midnight Glass Dark widgets use KDE's standard translation system (KI18n and GNU gettext). Plasma loads each widget's translations from the `contents/locale/` folder inside the widget, so translated widgets work as soon as the theme is installed.

| Widget | Translation domain | Template |
| :--- | :--- | :--- |
| Start Menu | `plasma_applet_com.win12.startmenu` | `plasma_applet_com.win12.startmenu.pot` |
| Search | `plasma_applet_com.win12.searchpill` | `plasma_applet_com.win12.searchpill.pot` |
| Dropzone | `plasma_applet_com.win12.dropzone` | `plasma_applet_com.win12.dropzone.pot` |
| Show Desktop | `plasma_applet_com.win12.showdesktop` | `plasma_applet_com.win12.showdesktop.pot` |

The Task View button has no visible text, so it has no template.

## Adding a language

You need GNU gettext (`gettext` package on every distro).

```bash
./scripts/translations.sh init de      # creates po/de/*.po from the templates
# translate the msgstr lines in po/de/*.po with any .po editor (Lokalize, Poedit) or a text editor
./scripts/translations.sh build        # compiles them into each widget's contents/locale/
```

Then reinstall with `./scripts/install.sh` and log out and back in, or restart Plasma.

## After changing widget text

```bash
./scripts/translations.sh extract      # refresh the .pot templates
./scripts/translations.sh merge        # carry new strings into every po/<lang>/*.po
./scripts/translations.sh build
```

## Rules for widget code

- Wrap every visible string in `i18n("…")`.
- Use `i18nc("context for translators", "…")` when a word is ambiguous or contains a placeholder.
- Use `%1`, `%2` placeholders instead of joining strings with `+`.
- Do not translate values that KDE matches by name, such as the KWin shortcut names `"Overview"` and `"Show Desktop"` passed to `invokeShortcut`.

## Names in System Settings

Widget and theme names and descriptions come from each package's `metadata.json`. Translate them there by adding keys such as `"Name[de]"` and `"Description[de]"` next to `"Name"` and `"Description"`.
