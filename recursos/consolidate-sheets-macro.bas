Attribute VB_Name = "ConsolidateSheets"
'==============================================================================
' Consolidate the sheets of a workbook into a new workbook
' THORAAL - Software & Automation (Alejandro Toral) - version 1.0 (2026-12)
'------------------------------------------------------------------------------
' WHAT IT DOES
'   Copies the rows of every sheet in the active workbook into one table, in a NEW workbook.
'   Aligns columns by their header (row 1), even when they are in a different order.
'
' HOW TO USE IT
'   1. Open your workbook and press Alt+F11 to open the VBA editor.
'   2. Choose File > Import File and select this .bas file.
'   3. If needed, edit EXCLUDED_SHEETS (names separated by semicolons).
'   4. Go back to Excel, press Alt+F8 and run ConsolidateSheets.
'
' RULES
'   - Row 1 of each sheet is the header; data starts on row 2.
'   - Headers are compared ignoring case and leading or trailing spaces.
'   - A column that only exists in some sheets is left empty for the others.
'   - Excluded sheets, sheets without data and completely empty rows are skipped.
'   - A "Source sheet" column is added so you know where each row came from.
'
' SAFETY
'   - It only READS the original workbook: it does not change, move or delete its sheets or cells.
'   - The result is created in a new, unsaved workbook; you decide whether to save it.
'   - It uses no external files, internet, other programs or automatic execution.
'
' USE
'   Free sample resource. You may use and adapt it for your work.
'   Provided as is, without warranty: test it first on a copy of your workbook.
'==============================================================================
Option Explicit

' Sheets that are not consolidated, separated by semicolons. Example: "Instructions;Summary"
Private Const EXCLUDED_SHEETS As String = "Instructions"

' Name of the column that shows which sheet each row came from.
Private Const COLUMNA_ORIGEN As String = "Source sheet"

' Name of the result sheet in the new workbook.
Private Const NOMBRE_RESULTADO As String = "Consolidated"

' Format for columns that contain dates.
Private Const FORMATO_FECHA As String = "yyyy-mm-dd"

Private Const TITULO_MENSAJE As String = "Consolidate sheets"

'------------------------------------------------------------------------------
' Macro to run from Excel (Alt+F8). Shows a summary when finished.
'------------------------------------------------------------------------------
Public Sub ConsolidateSheets()
    Dim resumen As String
    Dim resultado As Workbook

    If ActiveWorkbook Is Nothing Then
        MsgBox "First open the workbook you want to consolidate.", vbExclamation, TITULO_MENSAJE
        Exit Sub
    End If

    Application.ScreenUpdating = False
    On Error GoTo Fallo
    Set resultado = ConsolidateWorkbook(ActiveWorkbook, resumen)
    Application.ScreenUpdating = True

    If resultado Is Nothing Then
        MsgBox resumen, vbExclamation, TITULO_MENSAJE
    Else
        MsgBox resumen, vbInformation, TITULO_MENSAJE
    End If
    Exit Sub

Fallo:
    Application.ScreenUpdating = True
    MsgBox "The consolidation could not be completed. The original workbook was not changed." & vbCrLf & Err.Description, vbCritical, TITULO_MENSAJE
End Sub

'------------------------------------------------------------------------------
' Consolidates the sheets of "origen" (source) into a new workbook and returns it.
' Returns Nothing when there is no data. "resumen" receives the message for the user.
'------------------------------------------------------------------------------
Public Function ConsolidateWorkbook(ByVal origen As Workbook, ByRef resumen As String) As Workbook
    Dim hoja As Worksheet
    Dim datos() As Variant          ' values of one sheet (read only)
    Dim hojas As New Collection     ' sheets being consolidated
    Dim mapas As New Collection     ' per sheet: source column -> result column
    Dim claves As New Collection    ' normalized header -> column number
    Dim nombres() As String         ' result headers
    Dim formatos() As String        ' number format of each column (taken from the first sheet where it appears)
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

    ' 1) Read headers and build the list of result columns.
    For Each hoja In origen.Worksheets
        If EstaExcluida(hoja.Name) Then
            omitidas = Agregar(omitidas, hoja.Name & " (excluded)")
        ElseIf Not LeerHoja(hoja, datos) Then
            omitidas = Agregar(omitidas, hoja.Name & " (no data)")
        Else
            Dim mapa() As Long
            Dim usadas As New Collection
            ReDim mapa(1 To UBound(datos, 2))
            Set usadas = New Collection
            For c = 1 To UBound(datos, 2)
                Dim encabezado As String
                encabezado = Trim$(CStr(datos(1, c)))
                If Len(encabezado) = 0 Then encabezado = "Column " & c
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
        resumen = "No data was found to consolidate."
        If Len(omitidas) > 0 Then resumen = resumen & vbCrLf & "Skipped sheets: " & omitidas
        Set ConsolidateWorkbook = Nothing
        Exit Function
    End If

    ' 2) Copy values into an in-memory array.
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

    ' 3) Write the result to a new workbook in a single operation.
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

    resumen = "Done: consolidated " & totalFilas & " rows from " & hojas.Count & " sheets: " & detalle & "." & vbCrLf
    If Len(omitidas) > 0 Then resumen = resumen & "Skipped sheets: " & omitidas & "." & vbCrLf
    resumen = resumen & "The original workbook was not changed. The result is in a new, unsaved workbook."
    Set ConsolidateWorkbook = libro
End Function

'------------------------------------------------------------------------------
' Helper functions
'------------------------------------------------------------------------------

' Reads the sheet from A1 to the last used cell. Returns False when there are no data rows.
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
    partes = Split(EXCLUDED_SHEETS, ";")
    For i = LBound(partes) To UBound(partes)
        If Clave(partes(i)) = Clave(nombre) And Len(Trim$(partes(i))) > 0 Then
            EstaExcluida = True
            Exit Function
        End If
    Next i
End Function

' Avoids repeated headers within a sheet: "Amount", "Amount (2)"...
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

' Returns the value stored in the collection under that key, or 0 if it does not exist.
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
