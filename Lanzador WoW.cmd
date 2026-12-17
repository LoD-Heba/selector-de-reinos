@echo off
rem Abre el Selector de Reinos sin dejar la consola abierta.
start "" powershell -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0Lanzador.ps1"
