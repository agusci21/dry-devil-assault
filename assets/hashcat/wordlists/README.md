# Diccionarios incluidos

`dd_common.txt` es un diccionario compacto de contraseñas frecuentes creado
para Dry Devil. Incluye patrones habituales de WiFi, nombres y términos en
español, además de variantes con mayúscula inicial y sufijos numéricos.

- Licencia: **AGPL-3.0**, la misma del proyecto. El contenido es propio; no
  deriva de `rockyou.txt` ni de otros diccionarios con licencia distinta.
- Formato: una contraseña por línea, UTF-8 sin BOM, sin comentarios ni líneas
  vacías.
- Tamaño reducido a propósito para caber en la Pi Zero 2 W.

Al listar diccionarios, Dry Devil copia este asset a
`<resources>/wordlists/dd_common.txt` (de forma idempotente) y lo muestra con el
origen `Incluido`. Las rutas del sistema (`/usr/share/wordlists`,
`/usr/share/hashcat`, `/opt/dry_devil/wordlists`) se siguen escaneando; para
auditorías más intensas se pueden instalar wordlists mayores del sistema o
apuntar un directorio personalizado desde la app.
