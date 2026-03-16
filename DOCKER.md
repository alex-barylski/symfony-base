# Docker Commands & Management

Complete guide for managing your Symfony Docker development environment.

---

## Table of Contents

1. [Quick Start](#quick-start)
2. [Shutdown Docker](#shutdown-docker)
3. [Restart Docker](#restart-docker)
4. [Complete Restart Cycle](#complete-restart-cycle)
5. [Check Status](#check-status)
6. [Common Issues & Solutions](#common-issues--solutions)
7. [Server-Level Commands](#server-level-commands)
   - [Composer Package Management](#composer-package-management)
   - [Symfony Console Commands](#symfony-console-commands)
   - [Testing](#testing)
   - [Database Commands](#database-commands)
   - [PHP Commands](#php-commands)
8. [Useful Commands](#useful-commands)
9. [Development Workflow](#development-workflow)
10. [Backup Before Major Changes](#backup-before-major-changes)
11. [Environment Variables](#environment-variables)
12. [Performance Tips](#performance-tips)
13. [Shutdown Scenarios](#shutdown-scenarios)
14. [Troubleshooting Checklist](#troubleshooting-checklist)
15. [Quick Reference Card](#quick-reference-card)
16. [Getting Help](#getting-help)

---

## Quick Start

```bash
# Start containers
docker compose up -d

# Stop containers
docker compose down

# View status
docker compose ps
```

---

## Shutdown Docker

### Option 1: Stop Everything (Preserves Data)
```bash
docker compose down
```
- Stops all containers
- Removes containers
- **Keeps database data** (volumes preserved)
- **Keeps vendor/ directory**

### Option 2: Stop and Clean Everything (Removes Data)
```bash
docker compose down -v
```
⚠️ **WARNING:** Deletes:
- All containers
- All volumes (database data LOST)
- Network configuration

### Option 3: Restart Without Stopping
```bash
docker compose restart
```
- Restarts running containers
- Doesn't remove anything
- Faster than down/up

---

## Restart Docker

### Full Restart (Most Common)
```bash
# 1. Stop everything
docker compose down

# 2. Start fresh
docker compose up -d

# 3. Wait for services to initialize
sleep 5

# 4. Check status
docker compose ps
```

### Restart with Rebuild (After Changing Dockerfile)
```bash
# Stops, rebuilds image, starts
docker compose up -d --build

# Or do it step by step:
docker compose down
docker compose build --no-cache
docker compose up -d
```

### Restart Just One Service
```bash
# Restart only the app service
docker compose restart app

# Restart only the database
docker compose restart db
```

### Restart with Fresh Build
```bash
# Remove old images first
docker image rm symfony-frankenphp:dev

# Then restart
docker compose up -d --build
```

---

## Complete Restart Cycle

Use this when something is broken and you need a fresh start:

```bash
#!/bin/bash
# Complete restart script

cd /Users/alexbarylski/Desktop/Simplisti/symfony-base

# 1. Stop everything
echo "Stopping containers..."
docker compose down

# 2. Remove old images (optional, forces rebuild)
echo "Removing old images..."
docker image rm symfony-frankenphp:dev 2>/dev/null || true

# 3. Rebuild and start
echo "Building and starting containers..."
docker compose up -d --build

# 4. Wait for initialization
echo "Waiting for services..."
sleep 5

# 5. Check status
echo "Status:"
docker compose ps

# 6. Show logs
echo -e "\nRecent logs:"
docker compose logs app | tail -20
```

Save this as `restart.sh` and run: `bash restart.sh`

---

## Check Status

### View Running Containers
```bash
docker compose ps
```

Expected output:
```
NAME         IMAGE                    STATUS
frankenphp   symfony-frankenphp:dev   Up (healthy)
postgres     postgres:16-alpine       Up
```

### View Logs
```bash
# All services
docker compose logs -f

# Just app
docker compose logs -f app

# Just database
docker compose logs -f db

# Last 50 lines
docker compose logs --tail=50 app

# Without following (-f removes live updates)
docker compose logs app
```

### View Specific Service Status
```bash
# App service details
docker compose ps app

# Database service details
docker compose ps db
```

---

## Common Issues & Solutions

### Container Won't Start

**Check logs:**
```bash
docker compose logs app
```

**Rebuild and restart:**
```bash
docker compose down
docker compose build --no-cache
docker compose up -d
```

### Port 8080 Already in Use

**Option A: Kill process using port**
```bash
# Find process
lsof -i :8080

# Kill it
kill -9 <PID>

# Restart Docker
docker compose down
docker compose up -d
```

**Option B: Change port in docker-compose.yml**
```yaml
ports:
  - "9090:8080"  # Changed from 8080:8080
```

Then access at: `http://localhost:9090`

### Database Connection Refused

**Restart just the database:**
```bash
docker compose restart db
sleep 3
docker compose restart app
```

**Or full restart:**
```bash
docker compose down -v
docker compose up -d
```

### Vendor Directory Missing or Out of Date

**Vendor is automatically synced via hot-link mounting.** If your IDE doesn't see type definitions:

**Rebuild to get latest vendor:**
```bash
docker compose down
docker compose up -d --build
```

**Or just restart:**
```bash
docker compose restart app
```

---

## Server-Level Commands

### Composer Package Management

```bash
# Install a new package
docker compose exec app composer require vendor/package

# Install a dev package
docker compose exec app composer require --dev vendor/package

# Remove a package
docker compose exec app composer remove vendor/package

# Update all dependencies
docker compose exec app composer update

# Update a specific package
docker compose exec app composer update vendor/package

# Show installed packages
docker compose exec app composer show

# Show specific package info
docker compose exec app composer show vendor/package

# Check for security vulnerabilities
docker compose exec app composer audit

# Install dependencies (from composer.json)
docker compose exec app composer install

# Optimize autoloader (production)
docker compose exec app composer install --no-dev --optimize-autoloader
```

### Symfony Console Commands

```bash
# List all available commands
docker compose exec app php bin/console list

# Clear cache
docker compose exec app php bin/console cache:clear

# Warm cache
docker compose exec app php bin/console cache:warmup

# Create a new controller
docker compose exec app php bin/console make:controller

# Create a new entity
docker compose exec app php bin/console make:entity

# Create a new form
docker compose exec app php bin/console make:form

# Create a new command
docker compose exec app php bin/console make:command

# Create a database
docker compose exec app php bin/console doctrine:database:create

# Drop database
docker compose exec app php bin/console doctrine:database:drop --force

# Create a migration
docker compose exec app php bin/console make:migration

# Run migrations
docker compose exec app php bin/console doctrine:migrations:migrate

# Rollback last migration
docker compose exec app php bin/console doctrine:migrations:migrate --down

# Show migration status
docker compose exec app php bin/console doctrine:migrations:status

# Debug routes
docker compose exec app php bin/console debug:router

# Debug services
docker compose exec app php bin/console debug:container

# Show environment variables
docker compose exec app php bin/console debug:container --env-vars
```

### Testing

```bash
# Run all tests
docker compose exec app php bin/phpunit

# Run a specific test file
docker compose exec app php bin/phpunit tests/Controller/HomeControllerTest.php

# Run tests in a specific directory
docker compose exec app php bin/phpunit tests/Unit/

# Run tests with coverage report
docker compose exec app php bin/phpunit --coverage-html var/coverage

# Run tests in watch mode (requires phpunit-watcher)
docker compose exec app vendor/bin/phpunit-watcher watch
```

### Database Commands

```bash
# Access database CLI
docker compose exec db psql -U app -d app

# Run a SQL query
docker compose exec db psql -U app -d app -c "SELECT * FROM users;"

# Backup database
docker compose exec db pg_dump -U app app > backup.sql

# Restore database
docker compose exec -T db psql -U app -d app < backup.sql

# Create a database
docker compose exec app php bin/console doctrine:database:create

# Reset database (drop and create)
docker compose exec app php bin/console doctrine:database:drop --force
docker compose exec app php bin/console doctrine:database:create
docker compose exec app php bin/console doctrine:migrations:migrate
```

### PHP Commands

```bash
# Check PHP version
docker compose exec app php --version

# Check PHP info
docker compose exec app php -i

# Check PHP extensions
docker compose exec app php -m

# Run PHP code
docker compose exec app php -r "echo phpinfo();"

# Check syntax of a file
docker compose exec app php -l path/to/file.php
```

## Useful Commands

### Execute Commands in Container

```bash
# Run Symfony console command
docker compose exec app php bin/console list

# Access PHP shell
docker compose exec app php -r "echo phpinfo();"

# Access database shell
docker compose exec db psql -U app -d app

# Create database
docker compose exec app php bin/console doctrine:database:create

# Run migrations
docker compose exec app php bin/console doctrine:migrations:migrate

# Run tests
docker compose exec app php bin/phpunit
```

### Check Service Health

```bash
# Full health check
curl -v http://localhost:8080

# Quick check (just status code)
curl -o /dev/null -w "%{http_code}" http://localhost:8080

# Test database
docker compose exec db psql -U app -d app -c "SELECT 1"
```

### Clean Up Docker

```bash
# Remove stopped containers
docker container prune

# Remove unused images
docker image prune

# Remove unused volumes
docker volume prune

# Remove everything unused (careful!)
docker system prune -a
```

---

## Development Workflow

### Daily Start
```bash
cd /Users/alexbarylski/Desktop/Simplisti/symfony-base
docker compose up -d
```

### During Development
- Edit files in `symfony/src/`, `symfony/templates/`, etc.
- Refresh browser at `http://localhost:8080`
- Changes appear instantly (hot reload)

### Daily Stop
```bash
docker compose down
```

Data is preserved, next start will be fast.

---

## Backup Before Major Changes

### Backup Database
```bash
docker compose exec db pg_dump -U app app > backup.sql
```

### Restore Database
```bash
docker compose exec -T db psql -U app -d app < backup.sql
```

---

## Environment Variables

### View Current Env
```bash
docker compose exec app php -r "print_r(getenv());"
```

### Common Variables
```bash
APP_ENV=dev           # Development mode
APP_DEBUG=1           # Debug mode enabled
PORT=8080             # Server port
DATABASE_URL=...      # Database connection
```

---

## Performance Tips

### Faster Restart
```bash
# Restart without rebuilding
docker compose restart
```

### Faster Rebuild
```bash
# Use Docker cache (rebuild only if Dockerfile changed)
docker compose build

# Force rebuild (ignore cache)
docker compose build --no-cache
```

### Monitor Resources
```bash
docker stats
```

---

## Shutdown Scenarios

### Quick Shutdown (Keep Everything)
```bash
docker compose stop
```
- Pauses containers
- Keeps data
- Restart with: `docker compose start`

### Clean Shutdown (Keep Data)
```bash
docker compose down
```
- Removes containers
- Keeps volumes (data safe)
- Restart with: `docker compose up -d`

### Reset Everything
```bash
docker compose down -v
docker image rm symfony-frankenphp:dev
docker compose up -d --build
```
- Removes everything
- Rebuilds from scratch
- Use if something is broken

---

## Troubleshooting Checklist

- [ ] Ran `docker compose down`
- [ ] Waited 2-3 seconds
- [ ] Ran `docker compose up -d`
- [ ] Waited 5 seconds for services
- [ ] Checked status: `docker compose ps`
- [ ] Checked logs: `docker compose logs app`
- [ ] Tried `docker compose up -d --build` to rebuild
- [ ] If still broken, run: `docker compose down -v && docker compose up -d --build`

---

## Quick Reference Card

| Task | Command |
|------|---------|
| Start | `docker compose up -d` |
| Stop | `docker compose down` |
| Restart | `docker compose restart` |
| Rebuild | `docker compose build --no-cache` |
| Logs | `docker compose logs -f app` |
| Status | `docker compose ps` |
| Database | `docker compose exec db psql -U app -d app` |
| Console | `docker compose exec app php bin/console` |
| Clean | `docker compose down -v` |

---

## Getting Help

```bash
# Docker Compose help
docker compose help

# Specific command help
docker compose up --help
docker compose down --help

# Check Docker version
docker --version
docker compose version
```

---

**Need to restart? Just run:** `docker compose down && docker compose up -d`
