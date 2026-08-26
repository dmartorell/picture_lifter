# Picture Lifter

Aplicación nativa en Swift para gestionar la fototeca del sistema en iPhone y transferir copias a Macs receptores dentro de la red doméstica. No transfiere a otros iPhone.

## Language

**Fototeca**:
La colección de imágenes y vídeos administrada por la app Fotos del sistema en el iPhone.
_Avoid_: galería, almacenamiento de la app

**Recurso multimedia**:
Una imagen o vídeo individual de la fototeca. Una Live Photo se transfiere como una unidad que conserva sus componentes.
_Avoid_: archivo, foto

**Mac receptor**:
Un Mac con la aplicación compañera instalada que recibe recursos multimedia desde uno o varios iPhone emparejados. Se abre como una ventana convencional para recibir, se configura inicialmente con una carpeta de recepción y permite cambiarla después.
_Avoid_: destino, servidor

**Transferencia doméstica**:
El envío cifrado y autenticado de copias de recursos multimedia entre el iPhone y un Mac receptor conectados a la misma red Wi‑Fi doméstica. No usa nube ni Internet, requiere emparejamiento inicial y queda en espera hasta que el Mac reaparezca tras una interrupción.
_Avoid_: sincronización, copia de seguridad

**Lote de transferencia**:
El conjunto de recursos multimedia enviados a un único Mac receptor. El receptor confirma cada recurso para que el lote pueda reanudarse sin duplicados. Un Mac procesa un lote activo cada vez y deja los demás en cola.
_Avoid_: envío múltiple, sincronización

**Fototeca inicial**:
La vista de producto inicial formada por una cuadrícula cronológica continua sin encabezados, con zoom, detalle a pantalla completa y selección múltiple. No incluye álbumes, búsqueda ni recuerdos.
_Avoid_: Fotos completa

**Carpeta de recepción**:
La carpeta elegida en un Mac receptor donde se guardan las copias recibidas, organizadas en subcarpetas por año y mes de captura, o por fecha de recepción si no existe fecha de captura. El Mac la recuerda y guarda los lotes posteriores directamente sin confirmación por lote. Conserva el nombre original y añade un sufijo único solo ante una colisión.
_Avoid_: importación en Fotos

**Instalación personal**:
La distribución de la aplicación exclusivamente en dispositivos propios del usuario, sin una distribución pública inicial.
_Avoid_: producto público, servicio para terceros

**Recurso remoto de iCloud**:
Un recurso multimedia de la fototeca cuyo original no está descargado en el iPhone. Requiere confirmación antes de descargarse para una transferencia y, en un lote sugerido, muestra su cantidad y tamaño estimado junto con el resto de descargas necesarias.
_Avoid_: recurso disponible localmente

**Duplicado idéntico**:
Un recurso multimedia con el mismo contenido que otro. La app lo detecta para evitar archivarlo repetidamente.
_Avoid_: duplicado visual

**Acceso limitado**:
El permiso de Fotos que permite a la app ver y gestionar solo los recursos multimedia seleccionados por el usuario, en lugar de toda la fototeca.
_Avoid_: acceso total

**Emparejamiento**:
La aprobación inicial entre un iPhone y un Mac receptor, realizada mediante QR o un código corto alternativo. Hace que el Mac pueda aparecer automáticamente para transferencias futuras y puede revocarse desde la gestión de dispositivos.
_Avoid_: descubrimiento sin aprobación

**Historial de transferencias**:
La vista que muestra el estado de cada lote, sus recursos enviados, omitidos y fallidos, y permite reintentar los fallidos. Si el Mac no tiene espacio, conserva el resto del lote como pendiente hasta que pueda reanudarse. Un recurso que se eliminó o dejó de estar autorizado antes de enviarse se marca como no disponible sin bloquear el lote.
_Avoid_: registro de sincronización

**Eliminación parcial**:
El resultado de eliminar una selección de recursos multimedia cuando algunos no pueden borrarse. La app elimina los recursos permitidos e identifica los que fallaron.
_Avoid_: eliminación atómica

**Archivo verificado**:
Un lote de transferencia cuyos recursos han sido recibidos y comprobados en el Mac receptor mediante hash, tamaño y tipo. Solo un archivo verificado puede proponerse para eliminarse de la fototeca del iPhone, inmediatamente tras su comprobación.
_Avoid_: transferencia completada, copia de seguridad

**Limpieza propuesta**:
La acción posterior a un archivo verificado que propone borrar los recursos de ese lote. Permite excluir recursos antes de usar la confirmación nativa de iOS, deja los lotes rechazados como listos para liberar después y explica que los recursos permanecen 30 días en Eliminado recientemente antes de liberar espacio definitivamente. Muestra el tamaño de cada lote, sin calcular métricas globales de espacio, y no genera notificaciones ni recordatorios de limpieza.
_Avoid_: borrado automático

**Candidato a liberar**:
Un recurso multimedia que la app propone archivar y borrar para recuperar espacio. Se puede seleccionar manualmente o desde una vista ordenada por espacio recuperable, incluyendo por mes, categoría o rango de tamaño. Excluye por defecto favoritos y recursos de los últimos 90 días, y combina tamaño, antigüedad y tipo para priorizarlos.
_Avoid_: recurso para borrar

**Lote sugerido**:
Un grupo revisable de candidatos a liberar, agrupado por mes o tamaño. El usuario debe aprobarlo y puede excluir recursos antes de archivarlo.
_Avoid_: archivo automático

**Catálogo de archivo**:
El registro local del Mac receptor que conserva lote, fecha, recursos, hashes y ubicación de las copias archivadas.
_Avoid_: segunda fototeca

**Recibo visual de archivo**:
La confirmación que aparece automáticamente tras verificar un lote archivado y muestra miniaturas de sus recursos para que el usuario revise visualmente qué se copió antes de decidir si los borra del iPhone.
_Avoid_: segunda galería
