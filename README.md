# Selector de Reinos para WoW 3.3.5a

Lanzador para World of Warcraft 3.3.5a (Wrath of the Lich King) que permite cambiar de servidor privado con un clic, sin editar `realmlist.wtf` a mano. La ventana imita la pantalla de login del juego.

![Captura](docs/captura.png)

## Qué hace

- Lista de reinos con indicador de estado (verde si el servidor de login responde, rojo si no).
- Al pulsar **Jugar** escribe el realmlist elegido y abre `Wow.exe`.
- Actualiza también la línea `realmList` de `WTF\Config.wtf`, que el cliente guarda y puede pisar el realmlist.
- Antes del primer cambio guarda una copia de los archivos originales en `respaldo\`.
- Añadir y quitar reinos desde la ventana, recuerda el último usado y puede crear un acceso directo en el escritorio con el ícono de WoW.
- Detecta solo la carpeta del juego y su idioma (esES, enUS, esMX, ptBR…). Si no la encuentra, te deja elegirla.

## Requisitos

- Windows 10 u 11 (usa PowerShell 5.1 y .NET Framework, que ya vienen con Windows).
- Un cliente de WoW 3.3.5a.

## Instalación

1. Descarga el repositorio (botón **Code → Download ZIP**) y descomprímelo donde quieras.
2. Abre **`Lanzador WoW.cmd`**.
3. La primera vez busca tu carpeta de WoW. Si no la encuentra, elige la carpeta que contiene `Wow.exe`.
4. Opcional: pulsa **Acceso directo** para tener el lanzador en el escritorio.

Si Windows muestra un aviso de SmartScreen o de archivo descargado, haz clic derecho en el ZIP → **Propiedades → Desbloquear** antes de descomprimir.

## Lista de servidores

Se guarda en `servidores.txt` (se crea a partir de `servidores.ejemplo.txt`). Formato:

```
Nombre = direccion[:puerto]
Warmane = logon.warmane.com
```

## Sobre el arte del juego

Este repositorio **no incluye archivos de Blizzard**. La primera vez que se abre, el lanzador lee los MPQ de **tu propio cliente** (solo lectura) y saca de ahí la pantalla de carga, las fuentes y el botón del login hacia la carpeta `assets\`, que no se sube a git. Si algún recurso no existe en tu cliente, usa un diseño de reemplazo.

El lector de MPQ/BLP está en `src/MpqLite.cs` y se compila al vuelo con PowerShell.

## Estructura

```
Lanzador WoW.cmd          inicio sin consola
Lanzador.ps1              lógica y ventana (WPF)
src/Lanzador.xaml         diseño de la ventana
src/MpqLite.cs            lector de MPQ y BLP2
servidores.ejemplo.txt    lista inicial de reinos
```

Para probar cambios sin tocar el cliente: `powershell -STA -File Lanzador.ps1 -Captura prueba.png` dibuja la ventana en una imagen y sale.

## Aviso legal

World of Warcraft y sus recursos son marcas y propiedad de Blizzard Entertainment. Este proyecto no está afiliado ni respaldado por Blizzard. El código se publica bajo licencia MIT.
