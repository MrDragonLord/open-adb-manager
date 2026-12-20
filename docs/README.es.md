# Open ADB Manager — Gestión de aplicaciones de Android

[English](../README.md) · [Русский](README.ru.md) · [Deutsch](README.de.md) · Español

Open ADB Manager permite gestionar aplicaciones de Android desde Windows,
Linux y macOS. Conecta el teléfono por USB o Wi-Fi, busca una aplicación por
el nombre del paquete y desactívala para el usuario actual de Android.
Puedes guardar la selección y reutilizarla en otro teléfono.

**[Descargar para Windows, Linux o macOS](https://github.com/MrDragonLord/open-adb-manager/releases/latest)** · [Compilar desde el código fuente](../CONTRIBUTING.md#build)

![Lista de aplicaciones con nombres de paquetes, versiones y tamaños de APK](screenshots/apps-es.png)

## Primera conexión

1. Extrae todo el contenido del archivo para tu sistema.
   Ejecuta `OpenADBManager.exe` en Windows, `./open-adb-manager` en Linux
   u `Open ADB Manager.app` en macOS 12 o posterior (Apple Silicon e Intel).
   En Debian y Ubuntu también puedes instalar el paquete `.deb`.
2. Instala [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools).
   Si el programa no encuentra `adb`, elige el ejecutable en **Ajustes →
   Herramientas externas**.
3. Activa la **Depuración por USB** en las opciones para desarrolladores.
   Conecta el teléfono con un cable de datos, desbloquéalo y autoriza el acceso
   desde el ordenador. La lista de aplicaciones se carga automáticamente.

En Android 11 o posterior, elige **Conectar por Wi-Fi → Vincular**. Introduce
la dirección, el puerto y el código de seis cifras que aparecen en la ventana
de vinculación del teléfono. Para **Conectar**, usa el puerto de la pantalla
principal de **Depuración inalámbrica**. Los dos puertos suelen ser distintos.

## Desactivar una aplicación y volver a activarla

Marca un paquete que conozcas, elige **Desactivar → Aplicar** y comprueba el
nombre del paquete antes de confirmar. Para deshacer el cambio, abre **Inactivas**,
marca el mismo paquete y elige **Activar**.

**Guardar lista** crea un archivo de texto con un nombre de paquete por línea.
**Cargar lista** marca los paquetes que coinciden. Puedes revisar la selección
antes de aplicar los cambios.

> [!WARNING]
> Desactivar componentes del sistema puede dejarte sin pantalla de inicio,
> teclado o conexión de red. **Guardar APK** guarda el instalador sin las
> cuentas ni los datos de la aplicación. **Restaurar** solo funciona si
> Android conserva una copia del paquete.

## Otras funciones

- Arrastra un APK o un conjunto de APK divididos para tu dispositivo a la ventana.
  Los paquetes divididos se exportan como `.apks`. No se admiten archivos OBB
  ni la selección automática de variantes.
- Para instalar los mismos archivos en otro teléfono, elige **Instalar APK →
  Guardar lista de APK**. Guarda el archivo `.apklist` junto a los instaladores.
  Arrástralo a la ventana para revisar la cola.
- En **Herramientas** puedes hacer capturas, grabar la pantalla, cambiar la
  resolución y ver los procesos. Para duplicar la pantalla en directo se
  necesita una instalación independiente de `scrcpy`.
- En **Consola** puedes ejecutar comandos y filtrar logcat. Comprueba el número
  de serie del dispositivo antes de ejecutar un comando.

No hay cuentas, publicidad, analítica ni funciones de pago.

Para obtener los iconos y nombres de las aplicaciones, Open ADB Manager copia
una [utilidad](../device/src/org/openadb/manager/Catalog.java) al teléfono
al conectarlo, la ejecuta mediante ADB y después la elimina. Para omitir
este paso, desactiva **Cargar datos al conectar** en **Ajustes**.

[Compilación, pruebas y traducciones](../CONTRIBUTING.md) · [Licencia MIT](../LICENSE)
