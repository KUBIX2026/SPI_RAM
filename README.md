# SPI-RAM

Almacenamiento de información respecto al proceso de creación del dispositivo de la consola y desarrollo conceptual de las etapas tempranas del diseño general del dispositivo.

La creación de los diagramas se hizo mediante código "mermaid" con asistencia de Gemini by Google para la sintaxis pero de diseño propio, se crean dos archivos cuando aplique; uno para visibilidad del código y el otro para visibilidad de la gráfica. Pará mejorar visibilidad se usan formatos estandarizados de imagen .PNG .PDF o edición directa de los archivos dentro del .md. Se indica en cada caso cuál corresponderá para efectos de visibilidad.

Para información respecto al procedimiento del controlador para la RAM ir a [spiram_ctrl](/spiram_ctrl), para información relevante de la propuesta del flujo de la consola ir a [Main Flowchart](/diagramas/Main%20Flowchart) y para la propuesta de diseño referenciar [Console Design](/diagramas/Console%20Design). Los diagramas del funcionamiento del módulo de memoria RAM se encuentran en [diagramas](/cores/spiram/diagramas)

Los archivos pertinentes del controlador de la memoria ram se encuentran en las carpetas [rtl](/cores/spiram/rtl) y [firmware](/cores/spiram/firmware): en la primera carpeta se encuentra la descripción del circuito del controlador en verilog junto a sus modelos de simulación `_TB.v` que corren bajo la estructura del repositorio de digital_UN, considerando el adaptador perip_spiram.v para los registros CSR, en la segunda carpeta está el controlador de software hwspiram.c que permite el uso de las funciones que por dentro llenan los registros de perip_spiram y el test_spiram.c como programa de prueba.

Para la integración con la consola KUBIX no debe usarse ningún controladr .c ya que la memoria QSPI-RAM pasa a funcionar como RAM del procesador, los archivos spiram_test.c y spiram_stress.c se crearon exclusivamente como programas de prueba encargados de escribir y leer con punteros. 

## Integrantes de equipo
1. Daniel Eduardo Ballén Baena
2. Andrés Felipe Hortúa Ñustes
