Attribute VB_Name = "ConsolidarHojas"
'==============================================================================
' Consolidar hojas de un libro en un libro nuevo
' THORAAL - Software & Automation (Alejandro Toral) - versión 1.0 (2026-12)
'------------------------------------------------------------------------------
' QUÉ HACE
'   Copia las filas de todas las hojas del libro activo a una sola tabla, en un libro NUEVO.
'   Alinea las columnas por su encabezado (fila 1), aunque estén en distinto orden.
'
' CÓMO USARLA
'   1. Abre tu libro y presiona Alt+F11 para abrir el editor de VBA.
'   2. Elige Archivo > Importar archivo y selecciona este archivo .bas.
'   3. Si lo necesitas, edita HOJAS_EXCLUIDAS (nombres separados por punto y coma).
'   4. Vuelve a Excel, presiona Alt+F8 y ejecuta ConsolidarHojas.
'
' REGLAS
'   - La fila 1 de cada hoja se toma como encabezado; los datos empiezan en la fila 2.
'   - Los encabezados se comparan sin distinguir mayúsculas ni espacios al inicio o final.
'   - Una columna que solo existe en algunas hojas queda vacía en las demás.
'   - Se omiten las hojas excluidas, las hojas sin datos y las filas totalmente vacías.
'   - Se agrega la columna «Hoja de origen» para saber de dónde viene cada fila.
'
' SEGURIDAD
'   - Solo LEE el libro original: no modifica, mueve ni elimina sus hojas o celdas.
'   - El resultado se crea en un libro nuevo sin guardar; tú decides si guardarlo.
'   - No usa archivos externos, internet, otros programas ni ejecución automática.
'
' USO
'   Recurso gratuito de ejemplo. Puedes usarlo y adaptarlo para tu trabajo.
'   Se entrega tal cual, sin garantía: pruébalo primero con una copia de tu libro.
'==============================================================================
Option Explicit

' Hojas que no se consolidan, separadas por punto y coma. Ejemplo: "Instrucciones;Resumen"
Private Const HOJAS_EXCLUIDAS As String = "Instrucciones"

' Nombre de la columna que indica la hoja de procedencia de cada fila.
Private Const COLUMNA_ORIGEN As String = "Hoja de origen"

' Nombre de la hoja con el resultado en el libro nuevo.
Private Const NOMBRE_RESULTADO As String = "Consolidado"

' Formato para las columnas que contienen fechas.
Private Const FORMATO_FECHA As String = "dd/mm/yyyy"

Private Const TITULO_MENSAJE As String = "Consolidar hojas"

'------------------------------------------------------------------------------
' Macro para ejecutar desde Excel (Alt+F8). Muestra un resumen al terminar.
'------------------------------------------------------------------------------
Public Sub ConsolidarHojas()
    Dim resumen As String
    Dim resultado As Workbook

    If ActiveWorkbook Is Nothing Then
        MsgBox "Abre primero el libro que quieres consolidar.", vbExclamation, TITULO_MENSAJE
        Exit Sub
    End If

    Application.ScreenUpdating = False
    On Error GoTo Fallo
    Set resultado = ConsolidarLibro(ActiveWorkbook, resumen)
    Application.ScreenUpdating = True

    If resultado Is Nothing Then
        MsgBox resumen, vbExclamation, TITULO_MENSAJE
    Else
        MsgBox resumen, vbInformation, TITULO_MENSAJE
    End If
    Exit Sub

Fallo:
    Application.ScreenUpdating = True
    MsgBox "No se pudo completar la consolidación. El libro original no se modificó." & vbCrLf & Err.Description, vbCritical, TITULO_MENSAJE
End Sub

'------------------------------------------------------------------------------
' Consolida las hojas de «origen» en un libro nuevo y lo devuelve.
' Devuelve Nothing si no hay datos. «resumen» recibe el texto para el usuario.
'------------------------------------------------------------------------------
Public Function ConsolidarLibro(ByVal origen As Workbook, ByRef resumen As String) As Workbook
    Dim hoja As Worksheet
    Dim datos() As Variant          ' valores de una hoja (solo lectura)
    Dim hojas As New Collection     ' hojas que se consolidan
    Dim mapas As New Collection     ' por hoja: columna de origen -> columna de destino
    Dim claves As New Collection    ' encabezado normalizado -> número de columna
    Dim nombres() As String         ' encabezados del resultado
    Dim formatos() As String        ' formato numérico de cada columna (tomado de la primera hoja donde aparece)
    Dim totalColumnas As Long
    Dim totalFilas As Long
    Dim omitidas As String
    Dim detalle As String
    Dim i As Long, f As Long, c As Long, k As Long

    ReDim nombres(1 To 1)
    ReDim formatos(1 To 1)
    totalColumnas = 1
    nombres(1) = COLUMNA_ORIGEN
    claves.Add 1, Clave(COLUMNA_ORIGEN)

    ' 1) Leer encabezados y armar la lista de columnas del resultado.
    For Each hoja In origen.Worksheets
        If EstaExcluida(hoja.Name) Then
            omitidas = Agregar(omitidas, hoja.Name & " (excluida)")
        ElseIf Not LeerHoja(hoja, datos) Then
            omitidas = Agregar(omitidas, hoja.Name & " (sin datos)")
        Else
            Dim mapa() As Long
            Dim usadas As New Collection
            ReDim mapa(1 To UBound(datos, 2))
            Set usadas = New Collection
            For c = 1 To UBound(datos, 2)
                Dim encabezado As String
                encabezado = Trim$(CStr(datos(1, c)))
                If Len(encabezado) = 0 Then encabezado = "Columna " & c
                encabezado = NombreUnico(usadas, encabezado)
                k = Buscar(claves, Clave(encabezado))
                If k = 0 Then
                    totalColumnas = totalColumnas + 1
                    ReDim Preserve nombres(1 To totalColumnas)
                    ReDim Preserve formatos(1 To totalColumnas)
                    nombres(totalColumnas) = encabezado
                    formatos(totalColumnas) = CStr(hoja.Cells(2, c).NumberFormat)
                    claves.Add totalColumnas, Clave(encabezado)
                    k = totalColumnas
                End If
                mapa(c) = k
            Next c
            hojas.Add hoja
            mapas.Add mapa
            totalFilas = totalFilas + FilasConDatos(datos)
        End If
    Next hoja

    If hojas.Count = 0 Then
        resumen = "No se encontraron datos para consolidar."
        If Len(omitidas) > 0 Then resumen = resumen & vbCrLf & "Hojas omitidas: " & omitidas
        Set ConsolidarLibro = Nothing
        Exit Function
    End If

    ' 2) Copiar los valores a una matriz en memoria.
    Dim salida() As Variant
    Dim esFecha() As Boolean
    Dim fila As Long, filasHoja As Long
    ReDim salida(1 To totalFilas + 1, 1 To totalColumnas)
    ReDim esFecha(1 To totalColumnas)
    For c = 1 To totalColumnas
        salida(1, c) = nombres(c)
    Next c
    fila = 1

    For i = 1 To hojas.Count
        Set hoja = hojas(i)
        LeerHoja hoja, datos
        mapa = mapas(i)
        filasHoja = 0
        For f = 2 To UBound(datos, 1)
            If Not FilaVacia(datos, f) Then
                fila = fila + 1
                filasHoja = filasHoja + 1
                salida(fila, 1) = hoja.Name
                For c = 1 To UBound(datos, 2)
                    salida(fila, mapa(c)) = datos(f, c)
                    If VarType(datos(f, c)) = vbDate Then esFecha(mapa(c)) = True
                Next c
            End If
        Next f
        detalle = Agregar(detalle, hoja.Name & " (" & filasHoja & ")")
    Next i

    ' 3) Escribir el resultado en un libro nuevo, de una sola vez.
    Dim libro As Workbook
    Dim destino As Worksheet
    Set libro = Workbooks.Add(xlWBATWorksheet)
    Set destino = libro.Worksheets(1)
    destino.Name = NOMBRE_RESULTADO
    destino.Range("A1").Resize(totalFilas + 1, totalColumnas).Value = salida
    For c = 2 To totalColumnas
        With destino.Range(destino.Cells(2, c), destino.Cells(totalFilas + 1, c))
            If esFecha(c) Then
                .NumberFormat = FORMATO_FECHA
            ElseIf Len(formatos(c)) > 0 And formatos(c) <> "General" Then
                .NumberFormat = formatos(c)
            End If
        End With
    Next c
    destino.Rows(1).Font.Bold = True
    destino.Range("A1").Resize(1, totalColumnas).EntireColumn.AutoFit

    resumen = "Listo: se consolidaron " & totalFilas & " filas de " & hojas.Count & " hojas: " & detalle & "." & vbCrLf
    If Len(omitidas) > 0 Then resumen = resumen & "Hojas omitidas: " & omitidas & "." & vbCrLf
    resumen = resumen & "El libro original no se modificó. El resultado está en un libro nuevo sin guardar."
    Set ConsolidarLibro = libro
End Function

'------------------------------------------------------------------------------
' Funciones auxiliares
'------------------------------------------------------------------------------

' Lee la hoja desde A1 hasta la última celda usada. Devuelve False si no hay filas de datos.
Private Function LeerHoja(ByVal hoja As Worksheet, ByRef datos() As Variant) As Boolean
    Dim usado As Range
    Dim ultimaFila As Long, ultimaColumna As Long
    Set usado = hoja.UsedRange
    ultimaFila = usado.Row + usado.Rows.Count - 1
    ultimaColumna = usado.Column + usado.Columns.Count - 1
    If ultimaFila < 2 Then Exit Function
    If ultimaColumna < 2 Then ultimaColumna = 2
    datos = hoja.Range(hoja.Cells(1, 1), hoja.Cells(ultimaFila, ultimaColumna)).Value
    LeerHoja = (FilasConDatos(datos) > 0)
End Function

Private Function FilasConDatos(ByRef datos() As Variant) As Long
    Dim f As Long
    For f = 2 To UBound(datos, 1)
        If Not FilaVacia(datos, f) Then FilasConDatos = FilasConDatos + 1
    Next f
End Function

Private Function FilaVacia(ByRef datos() As Variant, ByVal f As Long) As Boolean
    Dim c As Long
    For c = 1 To UBound(datos, 2)
        If Not IsEmpty(datos(f, c)) Then
            If Len(Trim$(CStr(datos(f, c)))) > 0 Then Exit Function
        End If
    Next c
    FilaVacia = True
End Function

Private Function EstaExcluida(ByVal nombre As String) As Boolean
    Dim partes() As String
    Dim i As Long
    partes = Split(HOJAS_EXCLUIDAS, ";")
    For i = LBound(partes) To UBound(partes)
        If Clave(partes(i)) = Clave(nombre) And Len(Trim$(partes(i))) > 0 Then
            EstaExcluida = True
            Exit Function
        End If
    Next i
End Function

' Evita encabezados repetidos dentro de una misma hoja: «Importe», «Importe (2)»...
Private Function NombreUnico(ByVal usadas As Collection, ByVal texto As String) As String
    Dim candidato As String
    Dim n As Long
    candidato = texto
    n = 1
    Do While Buscar(usadas, Clave(candidato)) <> 0
        n = n + 1
        candidato = texto & " (" & n & ")"
    Loop
    usadas.Add 1, Clave(candidato)
    NombreUnico = candidato
End Function

' Devuelve el valor guardado en la colección con esa clave, o 0 si no existe.
Private Function Buscar(ByVal coleccion As Collection, ByVal llave As String) As Long
    On Error Resume Next
    Buscar = coleccion(llave)
    If Err.Number <> 0 Then Buscar = 0
    Err.Clear
End Function

Private Function Clave(ByVal texto As String) As String
    Clave = "k_" & LCase$(Trim$(texto))
End Function

Private Function Agregar(ByVal lista As String, ByVal elemento As String) As String
    If Len(lista) = 0 Then
        Agregar = elemento
    Else
        Agregar = lista & ", " & elemento
    End If
End Function
