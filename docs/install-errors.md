# Installation error codes

The HorOS error screen displays the code for the first stage that failed. Details can be found in the `/var/log/horos-install-result.log` and `/var/log/archinstall/install.log` files within the live environment. Please save the relevant logs before retrying the installation or shutting down the system.

| Code | Stage                                                                      |
| ---- | -------------------------------------------------------------------------- |
| 10   | Failed to create installation configuration                                |
| 11   | Package preparation failed                                                 |
| 12   | Failed to unmount target partitions                                        |
| 13   | Failed to prepare existing partition                                       |
| 14   | Selected free space or EFI scheme is no longer valid                       |
| 15   | Target disk not found or its capacity has changed                          |
| 20   | Archinstall failed; the original exit code can be found in the results log |
| 21   | Failed to apply HorOS files                                                |
| 22   | Failed to prepare Plasma Setup or initial user services                    |
| 23   | HorOS wallpaper or Plasma wallpaper tool is missing                        |
| 24   | Papirus-Dark theme or Plasma icon tool is missing                          |
| 25   | Offline system installation (Limon) failed                                 |
| 31   | Installed HorOS root partition not found                                   |
| 32   | Failed to mount partitions for verification                                |
| 33   | Kernel file is missing                                                     |
| 34   | Initramfs file is missing                                                  |
| 35   | Plasma Setup service is missing or inactive                                |
| 36   | Bootloader files are missing                                               |
| 37   | Other boot verification errors                                             |
| 99   | Required selections for installation are missing                           |

If multiple issues occur, the error screen will display the first boot-check failure encountered. Other verification results can be found in the results log. The logs can be read using the `Shell` option.
