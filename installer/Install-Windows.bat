@echo off
title UntouchDesk Host Installer
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0install-windows.ps1"
