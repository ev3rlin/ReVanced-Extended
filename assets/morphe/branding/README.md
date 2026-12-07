# Morphe branding resources

Custom icon and header folders for Morphe's `Custom branding` (`customIcon`)
and `Change header` (`custom`) patch options, named and sized as the patches
require. Derived from `../../anddea/branding`, one folder per theme:

```
{youtube,music}/<theme>/
  launcher/   -> -OcustomIcon
  header/     -> -Ocustom
```

The themed monochrome icon is included as `launcher/drawable/` when the
original theme has one. Splash assets are not used by Morphe and are omitted.
