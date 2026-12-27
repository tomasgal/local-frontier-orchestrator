# Standalone KKM on Windows x64

Use CPython 3.12 x64. To build from the repository root on a connected build machine, run in PowerShell with a new output filename.

~~~powershell
python.exe -I kkm/build.py KKM.zip
~~~

Compare the archive SHA-256 with the builder's digest over a trusted channel. Extract into a fresh user-writable directory and open PowerShell there. This portable source kit excludes third-party binaries and corpora. On a connected Windows x64 machine with the extracted requirements.txt, obtain the pinned libzim 4.1.0 wheel (GPL-3.0-or-later per its metadata).

~~~powershell
python.exe -I -m pip download --only-binary=:all: --no-deps --require-hashes -r requirements.txt -d wheels
~~~

Transfer wheels alongside the extracted files for offline setup. Keep the upstream license with the wheel. Review source and license obligations before any redistribution. KKM requires neither LFO nor an inference server.

~~~powershell
python.exe -I -m venv .venv
.\.venv\Scripts\python.exe -I -m pip --disable-pip-version-check install --no-index --no-cache-dir --require-hashes --only-binary=:all: --find-links wheels -r requirements.txt
Copy-Item config.example.json config.json
~~~

Edit config.json as UTF-8. Set directories to a JSON array of absolute folder names using forward slashes, e.g. ["C:/Users/Example/Offline Books","D:/Books"]. Use your actual user folder. See [corpus acquisition](OFFLINE-KNOWLEDGE-SETUP.md). Files are read directly from each folder. Use ordinary directories without junctions or symlinks. For authorized mapped or UNC storage set allow_network_storage to true and grant the service account read access. Verify drive mappings in that account. Restart the affected interface after changing configuration or replacing books.

Start only the desired interfaces in separate terminals. Stop each with Ctrl+C.

~~~powershell
.\.venv\Scripts\python.exe -E -s -B service.py config.json api
.\.venv\Scripts\python.exe -E -s -B service.py config.json web
.\.venv\Scripts\python.exe -E -s -B service.py config.json kiwix
~~~

API defaults to loopback port 8097. Use LFO Test Connection or search in KKM Web on http://127.0.0.1:8096. Kiwix Web on http://127.0.0.1:8092 requires separately obtained [Kiwix tools](https://download.kiwix.org/release/kiwix-tools/) and an absolute kiwix.executable pointing to kiwix-serve.exe. Each interface has its own bind and port. For LAN use bind only the required interface to its private IPv4 address. Restrict inbound traffic to authorized clients with the firewall. The built-in listeners use HTTP without authentication. Never expose them publicly. Browser interfaces are independent of LFO policy.

For address conflicts choose a free port and update the client. If the catalog fails, check access, valid complete ZIM files and duplicate editions. For upgrades extract separately, recreate the environment and copy your existing config after reviewing the example. Keep the earlier directory for rollback.
