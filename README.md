# F99th DCSServerBot configuration

Discord controls used on the F99th Georgia Windows host. These command definitions use the DCSServerBot commands plugin. All ten commands require the configured Admin role and request an ephemeral reply.

| System | Discord commands |
| --- | --- |
| SRS | srs-status, srs-health, srs-start, srs-stop, srs-restart |
| Live Ops | liveops-status, liveops-health, liveops-start, liveops-stop, liveops-restart |

## Installation

1. Install DCSServerBot and enable its commands plugin. Install the SRS command-line server and the F99th Live Ops dashboard on the Windows host that executes commands. The dashboard source is available at https://github.com/jesusmataman1776/F99th-LiveOps.
2. Copy both PowerShell files from Scripts to C:\F99th\ServerOps\Scripts.
3. Copy config/services/cleanup.yaml into the matching config/services directory of your DCSServerBot installation. It removes messages older than one day from the two F99th in-game chat channels.
4. In the two scripts and commands.yaml, replace YOUR_WINDOWS_USER with the local Windows profile name. Verify the Python executable, Saved Games instance, and SRS installation paths. In LiveOps-Control.ps1 set $PublicURL to the public HTTPS address of your dashboard.
5. Back up your existing config/plugins/commands.yaml. Merge the ten entries under its existing commands key, or use the supplied file if you have no command definitions. Verify the Admin role mapping in your bot.
6. Restart DCSServerBot during a maintenance window. In the admin channel, run srs-status and liveops-health before using the start, stop, or restart commands.

The supplied configuration assumes a single SRS command-line instance on the host. SRS stop and restart target all processes with that executable name. SRS health checks port 5002. Live Ops uses C:\F99th\Dashboard\app.py and port 8765. Its health check expects public HTTPS access to be configured separately.
