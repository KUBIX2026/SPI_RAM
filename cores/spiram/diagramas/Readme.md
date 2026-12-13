# **Diagramas de flujo [IA asistido]**

## **Diagrama:** `Flujo general`

<p align="center">
  <img src="../../../Images/SPI_RAM.svg" alt="SPI_RAM">
</p>

## **Diagramas de funciones **

### **Diagrama:** ` Configuración 1-bit SPI`

<p align="center">
  <img src="../../../Images/Configurar%20controlador%20en%20modo%201-bit%20SPI.svg" alt="Configurar controlador en modo 1-bit SPI">
</p>

### **Diagrama:** `Transmisión comando habilitación Q-SPI`

<p align="center">
  <img src="../../../Images/Transmitir%20comando%20de%20habilitación%20Quad-SPI%200x35%20por%20SIO0.svg" alt="Transmitir comando de habilitación Quad-SPI 0x35 por SIO0">
</p>

### **Diagrama:** `Configuración bus interno a 4-bit SPI` 

<p align="center">
  <img src="../../../Images/Establecer%20bus%20interno%20en%20modo%204-bits%20_%20QPI.svg" alt="Establecer bus interno en modo 4-bits _ QPI">
</p>

# **Diagrama de bloques inicial [IA asistido]**

## **Diagrama:** `Diagrama de caja negra`

<p align="center">
  <img src="../../../Images/Blackbox.svg" alt="Blackbox spiram_ctrl">
</p>

# **Diagramas funcionales**

## **Diagrama:** `0_PROCESOS`

<p align="center">
  <img src="../../../Images/GENERAL.svg" alt="GENERAL function diagram">
</p>
 
## **Diagrama:** `1_RELOJ`

<p align="center">
  <img src="../../../Images/RELOJ.svg" alt="RELOJ function diagram">
</p>
 
## **Diagrama:** `3_VIGILANTE_CEM`

<p align="center">
  <img src="../../../Images/VIGILANTE_CEM.svg" alt="VIGILANTE_CEM method">
</p>
 
## **Diagrama:** `2_ESPERA`

<p align="center">
  <img src="../../../Images/ESPERA.svg" alt="ESPERA method">
</p>
 
## **Diagrama:** `4_SERIAL`

<p align="center">
  <img src="../../../Images/SERIAL.svg" alt="SERIAL method">
</p>
 
## **Diagrama:** `11_PAUSA_CEM`

<p align="center">
  <img src="../../../Images/PAUSA_CEM.svg" alt="PAUSA_CEM method">
</p>
 
## **Diagramas:** `12_ACTIVAR_CHIP` y `13_LIBERAR_CHIP`

<p align="center">
  <img src="../../../Images/ACTIVAR_CHIP.svg" alt="ACTIVAR_CHIP function">
  <img src="../../../Images/LIBERAR_CHIP.svg" alt="LIBERAR_CHIP function">
</p>
 
## **Diagrama:** `5_INICIALIZACION`

<p align="center">
  <img src="../../../Images/INICIALIZACIÓN.svg" alt="INICIALIZACIÓN function">
</p>
 
## **Diagrama:** `6_ACCESO`

<p align="center">
  <img src="../../../Images/ACCESO.svg" alt="ACCESO function">
</p>
 
## **Diagrama:** `7_DECODIFICACION`

<p align="center">
  <img src="../../../Images/DECODIFICACION.svg" alt="DECODIFICACIÓN function">
</p>
 
## **Diagrama:** `8_DIRECCIONAMIENTO`

<p align="center">
  <img src="../../../Images/DIRECCIONAMIENTO.svg" alt="DIRECCIONAMIENTO function">
</p>
 
## **Diagrama:** `9_ESCRITURA`

<p align="center">
  <img src="../../../Images/ESCRITURA.svg" alt="ESCRITURA function">
</p>
 
## **Diagrama:** `10_LECTURA`

<p align="center">
  <img src="../../../Images/LECTURA.svg" alt="LECTURA function">
</p>

# **Diagramas de estado**
 
## **Diagrama:** `E0_GENERAL` · **Equivale a:** `0_PROCESOS` (funcionales) y `B0 SPIRAM_CTRL` (bloques)

<p align="center">
  <img src="../../../Images/GENERAL_S.svg" alt="GENERAL_S diagram">
</p>
 
## **Diagrama de estados:** `E1_RELOJ` · **Diagrama funcional:** `1_RELOJ`

<p align="center">
  <img src="../../../Images/RELOJ_S.svg" alt="RELOJ_S method">
</p>
 
## **Diagrama de estados:** `E2_ESPERA` · **Diagrama funcional:** `2_ESPERA`

<p align="center">
  <img src="../../../Images/ESPERA_S.svg" alt="ESPERA_S method">
</p>
 
## **Diagrama de estados:** `E3_VIGILANTE_CEM` · **Diagrama funcional:** `3_VIGILANTE_CEM`

<p align="center">
  <img src="../../../Images/VIGILANTE_CEM_S.svg" alt="VIGILANTE_CEM_S method">
</p>
 
## **Diagrama de estados:** `E4_SERIAL` · **Diagrama funcional:** `4_SERIAL`

<p align="center">
  <img src="../../../Images/SERIAL_S.svg" alt="SERIAL_S method">
</p>
 
## **Diagrama de estados:** `E5_PAUSA_CEM` · **Diagrama funcional:** `11_PAUSA_CEM`

<p align="center">
  <img src="../../../Images/PAUSA_CEM_S.svg" alt="PAUSA_CEM_S method">
</p>
 
## **Diagrama de estados:** `E6_INICIALIZACION` · **Diagrama funcional:** `5_INICIALIZACION`

<p align="center">
  <img src="../../../Images/INICIALIZACIÓN_S.svg" alt="INICIALIZACIÓN_S function">
</p>
 
## **Diagrama de estados:** `E7_ACCESO` · **Diagrama funcional:** `6_ACCESO`

<p align="center">
  <img src="../../../Images/ACCESO_S.svg" alt="ACCESO_S function">
</p>
 
## **Diagrama de estados:** `E8_DIRECCIONAMIENTO` · **Diagrama funcional:** `8_DIRECCIONAMIENTO`

<p align="center">
  <img src="../../../Images/DIRECCIONAMIENTO_S.svg" alt="DIRECCIONAMIENTO_S function">
</p>
 
## **Diagrama de estados:** `E9_ESCRITURA` · **Diagrama funcional:** `9_ESCRITURA`

<p align="center">
  <img src="../../../Images/ESCRITURA_S.svg" alt="ESCRITURA_S function">
</p>
 
## **Diagrama de estados:** `E10_LECTURA` · **Diagrama funcional:** `10_LECTURA`

<p align="center">
  <img src="../../../Images/LECTURA_S.svg" alt="LECTURA_S function">
</p>

# **Diagramas de bloques**

## **B0 · Diagrama general**

<p align="center">
  <img src="../../../Images/SPIRAM_CTRL_B.svg" alt="SPIRAM_CTRL_B function">
</p>

## **Métodos**

### **B1 · RELOJ**

<p align="center">
  <img src="../../../Images/RELOJ_B.svg" alt="RELOJ_B function">
</p>

### **B2 · ESPERA**

<p align="center">
  <img src="../../../Images/ESPERA_B.svg" alt="ESPERA_B function">
</p>

### **B3 · VIGILANTE_CEM**

<p align="center">
  <img src="../../../Images/VIGILANTE_CEM_B.svg" alt="VIGILANTE_CEM_B function">
</p>

### **B4 · SERIAL**

<p align="center">
  <img src="../../../Images/SERIAL_B.svg" alt="SERIAL_B function">
</p>

## **Funciones**

### **B5 · PAUSA_CEM**

<p align="center">
  <img src="../../../Images/PAUSA_CEM_B.svg" alt="PAUSA_CEM_B function">
</p>

### **B6 · INICIALIZACIÓN**

<p align="center">
  <img src="../../../Images/INICIALIZACIÓN_B.svg" alt="INICIALIZACIÓN_B function">
</p>

### **B7 · ACCESO**

<p align="center">
  <img src="../../../Images/ACCESO_B.svg" alt="ACCESO_B function">
</p>

### **B8 · DECODIFICACIÓN**

<p align="center">
  <img src="../../../Images/DECODIFICACIÓN_B.svg" alt="DECODIFICACIÓN_B function">
</p>

### **B9 · DIRECCIONAMIENTO**

<p align="center">
  <img src="../../../Images/DIRECCIONAMIENTO_B.svg" alt="DIRECCIONAMIENTO_B function">
</p>

### **B10 · ESCRITURA**

<p align="center">
  <img src="../../../Images/ESCRITURA_B.svg" alt="ESCRITURA_B function">
</p>

### **B11 · LECTURA**

<p align="center">
  <img src="../../../Images/LECTURA_B.svg" alt="LECTURA_B function">
</p>
