# Create a WordPress Site with Docker (in 1 Command)

Spin up a fully working WordPress site with MySQL using Docker — in one command. No manual config needed.

---

## What You Get

- A **WordPress** site running in Docker — fully installed, no setup wizard
- A **MySQL** database with auto-generated credentials
- An **admin account** ready to log in with
- Accessible at **http://yoursite.localhost** in your browser
- Search engine indexing **disabled** by default
- All credentials saved to a `.env` file for reference

---

## Prerequisites

### Install Docker Desktop

If you don't have Docker installed, download it here:

| Platform    | Link                                                                          |
| ----------- | ----------------------------------------------------------------------------- |
| **Windows** | [Docker Desktop for Windows](https://www.docker.com/products/docker-desktop/) |
| **Mac**     | [Docker Desktop for Mac](https://www.docker.com/products/docker-desktop/)     |
| **Linux**   | [Docker Engine Install Guide](https://docs.docker.com/engine/install/)        |

After installing:

1. Open Docker Desktop
2. Wait for it to finish starting (the whale icon in your taskbar should stop animating)
3. You're ready!

---

## Quick Start

### Windows (PowerShell)

```powershell
.\windows\create.ps1
```

> **First time?** If you get an "execution policy" error, run this first:
>
> ```powershell
> Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
> ```

### Mac / Linux (Terminal)

```bash
bash mac/create.sh
```

---

## What the Script Does

1. **Checks Docker** — Makes sure Docker is installed and running
2. **Asks for a site name** — e.g., `myblog`
3. **Asks for a site title** — defaults to the site name
4. **Asks for admin credentials** — you can set your own or use auto-generated ones (username: `admin`, password: random)
5. **Asks for admin email** — defaults to `admin@example.com`
6. **Generates database credentials** — secure random MySQL username and password
7. **Creates project files** — Sets up a folder with `docker-compose.yml` and `.env`
8. **Starts containers** — Pulls WordPress and MySQL images, starts everything
9. **Auto-installs WordPress** — Completes the setup wizard, sets the site URL, disables search engine indexing
10. **Shows your URL + login** — Open the site and log in immediately

---

## Example Run

```
========================================
  Docker WordPress Site Creator
========================================

✓ Docker is installed and running

Enter a name for your site (e.g. myblog): myblog
Site title [Myblog]:
Set a custom admin username and password? (y/N): N
Admin email [admin@example.com]:

✓ Generated secure database credentials
✓ Created project folder: myblog/
✓ Created .env file with all credentials
✓ Created docker-compose.yml

Starting WordPress and MySQL containers...
Waiting for WordPress to be ready...
Running WordPress setup wizard automatically...
✓ WordPress installed and configured!
Setting site URL to http://myblog.localhost...
✓ Site URL configured!

========================================
  Your WordPress site is live!
========================================

  Site URL:       http://myblog.localhost
  Admin panel:    http://myblog.localhost/wp-admin

  Admin login:
    Username:     admin
    Password:     aB3kF9mNx2pQ7wYz
    Email:        admin@example.com

  Database credentials (saved in sites/myblog/.env):
    DB Name:      wordpress
    DB User:      wp_myblog
    DB Password:  xK7qR2nL5vW9mP3j
```

---

## Managing Your Site

All commands should be run from inside your site's folder (e.g., `cd myblog`).

| Action                      | Command                         |
| --------------------------- | ------------------------------- |
| **Stop** your site          | `docker compose down`           |
| **Start** your site again   | `docker compose up -d`          |
| **View** running containers | `docker compose ps`             |
| **View** WordPress logs     | `docker compose logs wordpress` |

### Deleting a Site

To fully remove a site (containers, data, and folder), run the delete script from the main project folder:

**Windows:**

```powershell
.\windows\delete.ps1
```

**Mac / Linux:**

```bash
bash mac/delete.sh
```

It will list your sites, let you pick one, and ask you to confirm before deleting.

---

## Browser Compatibility

The `.localhost` domain works automatically in:

- ✅ **Google Chrome** — Works out of the box
- ✅ **Microsoft Edge** — Works out of the box
- ✅ **Brave** — Works out of the box
- ⚠️ **Firefox** — May need `about:config` → set `network.dns.localDomains` to your domain
- ⚠️ **Safari** — May not resolve `.localhost` subdomains

If `.localhost` doesn't work in your browser, you can always use `http://localhost` instead.

---

## Troubleshooting

### "Port 80 is already in use"

The script will automatically try port `8080` instead. Your URL will be `http://yoursite.localhost:8080`.

To free up port 80:

- **Windows:** Check if IIS or another web server is running
- **Mac:** Check for Apache with `sudo apachectl stop`
- **Linux:** Check with `sudo lsof -i :80`

### "Docker is not running"

Open Docker Desktop and wait for it to fully start. The whale icon in your taskbar/menu bar should be steady (not animating).

### "Cannot connect to the Docker daemon"

- **Windows/Mac:** Make sure Docker Desktop is open
- **Linux:** Start Docker with `sudo systemctl start docker`

### WordPress shows "Error establishing a database connection"

The MySQL container might still be starting up. Wait 30 seconds and refresh. The script includes health checks so MySQL should be ready before WordPress starts.

---

## Project Structure

The repository:

```
create-docker-wordpress/
├── windows/
│   ├── create.ps1    # Create a site (PowerShell)
│   └── delete.ps1    # Delete a site (PowerShell)
├── mac/
│   ├── create.sh     # Create a site (Bash)
│   └── delete.sh     # Delete a site (Bash)
├── sites/                    # All your WordPress sites live here
└── README.md
```

Each site gets its own folder inside `sites/`:

```
sites/
└── myblog/
    ├── docker-compose.yml    # Container configuration
    └── .env                  # All credentials (admin + database)
```

Docker stores the actual WordPress files and database data in Docker volumes, keeping your project folder clean.

## License

MIT — Use it however you'd like.
