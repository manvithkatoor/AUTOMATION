# Linux Server Health Report

A Bash-based Linux administration project for collecting server health metrics and presenting them in a responsive HTML dashboard.

## Project Overview

System administrators need a simple way to review the health and resource utilization of Linux servers.

This project automates the collection of key system information and presents it in a readable HTML report.

Target environment: Ubuntu Linux on AWS EC2.

## Project Structure

.
├── README.md
├── setup.sh
├── index.html
└── syshealth.sh

## Project Objectives

- Collect OS name and version.
- Identify hostname and IP address.
- Monitor server uptime.
- Monitor running processes.
- Check CPU load average.
- Monitor RAM utilization.
- Check root filesystem usage.
- Check inode utilization.
- Identify directories consuming disk space.
- Generate an HTML health report.
- Schedule automatic reports using Cron.

## Technologies

- AWS EC2
- Ubuntu Linux
- Bash Shell Scripting
- HTML5
- CSS3
- JavaScript
- Linux Administration Commands
- Cron

## Prerequisites

- Ubuntu Linux server.
- AWS EC2 access (recommended).
- Bash shell.
- Python 3 for HTML validation.
- SSH access to the server.
- syshealth.sh health collector for live monitoring.

Optional:
- xdg-open for opening the report in a graphical browser.

## Installation

### Step 1: Clone the repository

git clone <REPOSITORY_URL>

### Step 2: Enter the project directory

cd Automation

### Step 3: Give execution permission

chmod +x setup.sh

### Step 4: Run the setup script

./setup.sh

The setup script will:

- Check required dependencies.
- Validate index.html.
- Check syshealth.sh syntax if available.
- Set executable permissions.
- Open the HTML dashboard when a graphical desktop is available.

### Step 5: Run the health monitoring script

Once syshealth.sh has been implemented:

chmod +x syshealth.sh

./syshealth.sh

Use sudo only when elevated permissions are required.

## Usage

Run project validation:

./setup.sh

Validate without opening a browser:

./setup.sh --no-open

Open the dashboard manually:

xdg-open index.html

On a headless AWS EC2 server, download the report and open it on your local computer.

## Planned Monitoring Metrics

| Metric | Linux Command |
|---|---|
| OS Details | hostnamectl |
| IP Address | hostname -I |
| Uptime | uptime |
| Processes | ps |
| CPU Load | /proc/loadavg |
| RAM Usage | free -m |
| Disk Usage | df -h |
| Inode Usage | df -i |
| Large Directories | du -sh |

## Project Status

- [x] README documentation
- [x] Setup script
- [x] HTML dashboard template
- [ ] Linux health monitoring logic
- [ ] Dynamic HTML report generation
- [ ] Cron scheduling
- [ ] Email notifications
- [ ] AWS EC2 testing

## Security

- Never commit AWS credentials or private SSH keys.
- Review scripts before running with sudo.
- Restrict access to generated server reports.
- Do not expose infrastructure information publicly.

## Author

Manvith Katoor

Linux Administration | Shell Scripting | DevOps