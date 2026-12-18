-- AIM V8 (Jugadores + NPCs) | Cabeza / Torso | Enemigos vs Aliados
-- Menú cuadrado redimensionable | Carpetas | Botones arrastrables (móvil y PC)
-- Detección de muertos: suelta al NPC/jugador muerto al instante
-- LocalScript (StarterPlayer > StarterPlayerScripts)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then return end
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local Config = {
    Activo = true,
    MostrarCirculo = true,
    RevisarParedes = true,
    Radio = 120,
    Rango = 600,
    Fuerza = 5, -- 1 = suave, 10 = fijado instantáneo
    Parte = "Cabeza",
    ObjetivosJugadores = true,
    ObjetivosNPCs = true,
    SoloEnemigos = true,
    IgnorarSinEquipo = false,
}

local PARTES = {
    Cabeza = {"Head"},
    Torso = {"UpperTorso", "Torso", "HumanoidRootPart"},
}

local VERDE   = Color3.fromRGB(46, 204, 113)
local ROJO    = Color3.fromRGB(231, 76, 60)
local AZUL    = Color3.fromRGB(50, 130, 220)
local GRIS    = Color3.fromRGB(55, 60, 80)
local FONDO   = Color3.fromRGB(20, 25, 45)
local CARPETA = Color3.fromRGB(35, 45, 75)
local APAGADO = Color3.fromRGB(160, 165, 180)
local BLANCO  = Color3.new(1, 1, 1)

local Target = nil

-- ===== REGISTRO DE HUMANOIDES =====
local Humanoides = {}
local function Registrar(obj)
    if obj:IsA("Humanoid") then
        Humanoides[obj] = true
        -- Al morir suelta ese objetivo de inmediato (no espera al siguiente frame)
        obj.Died:Connect(function()
            if Target == obj then Target = nil end
        end)
    end
end
for _, obj in ipairs(Workspace:GetDescendants()) do Registrar(obj) end
Workspace.DescendantAdded:Connect(Registrar)
Workspace.DescendantRemoving:Connect(function(obj)
    if obj:IsA("Humanoid") then Humanoides[obj] = nil end
end)

-- ===== EQUIPOS =====
local function JugadorDe(modelo)
    if not modelo then return nil end
    if modelo == LocalPlayer.Character then return LocalPlayer end
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character == modelo then return p end
    end
    return nil
end

-- true = aliado · false = enemigo · nil = sin equipo
local function Relacion(jugador)
    if not jugador or jugador == LocalPlayer then return true end
    if LocalPlayer.Neutral or jugador.Neutral then return nil end
    if LocalPlayer.Team and jugador.Team then
        return jugador.Team == LocalPlayer.Team
    end
    return LocalPlayer.TeamColor == jugador.TeamColor
end

local function EsObjetivo(modelo)
    local jugador = JugadorDe(modelo)
    if jugador then
        if jugador == LocalPlayer then return false end
        if not Config.ObjetivosJugadores then return false end
        if Config.SoloEnemigos then
            local r = Relacion(jugador)
            if r == true then return false end
            if r == nil and Config.IgnorarSinEquipo then return false end
        end
        return true, "Jugador", jugador
    end
    if not Config.ObjetivosNPCs then return false end
    return true, "NPC", nil
end

local function ObtenerParte(modelo)
    for _, nombre in ipairs(PARTES[Config.Parte]) do
        local parte = modelo:FindFirstChild(nombre)
        if parte then return parte end
    end
end

local function Evaluar(hum)
    local modelo = hum and hum.Parent
    if not modelo or not modelo:IsA("Model") then return end

    -- ===== DETECCIÓN DE MUERTOS (único cambio respecto al original) =====
    -- 1) Sin salud
    if hum.Health <= 0 then return end
    -- 2) Estado muerto del Humanoid (cubre juegos que no tocan Health al caer)
    if hum:GetState() == Enum.HumanoidStateType.Dead then return end
    -- 3) Sin raíz (cuerpo destruido / ragdoll sin HumanoidRootPart)
    if not modelo:FindFirstChild("HumanoidRootPart") then return end
    -- 4) Nombres comunes de cadáver/ragdoll (busca dentro de todo el modelo)
    if modelo:FindFirstChild("Ragdoll", true) or modelo:FindFirstChild("Dead", true)
        or modelo:FindFirstChild("Corpse", true) or modelo:FindFirstChild("Cadaver", true) then
        return
    end

    local ok, tipo, jugador = EsObjetivo(modelo)
    if not ok then return end

    local parte = ObtenerParte(modelo)
    local camara = Workspace.CurrentCamera
    if not parte or not camara then return end

    local origen = camara.CFrame.Position
    local direccion = parte.Position - origen
    local dist = direccion.Magnitude
    if dist > Config.Rango then return end

    local punto, visible = camara:WorldToViewportPoint(parte.Position)
    if not visible then return end
    local centro = camara.ViewportSize / 2
    if (Vector2.new(punto.X, punto.Y) - centro).Magnitude > Config.Radio then return end

    if Config.RevisarParedes then
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {LocalPlayer.Character}
        local golpe = Workspace:Raycast(origen, direccion, params)
        if golpe and not golpe.Instance:IsDescendantOf(modelo) then return end
    end

    return parte, dist, modelo, jugador, tipo
end

local function BuscarObjetivo()
    local mejor, minDist = nil, math.huge
    for hum in pairs(Humanoides) do
        local parte, dist = Evaluar(hum)
        if parte and dist < minDist then
            mejor, minDist = hum, dist
        end
    end
    return mejor
end

-- ===== INTERFAZ: utilidades =====
local anterior = PlayerGui:FindFirstChild("AimV8")
if anterior then anterior:Destroy() end

local function Crear(clase, props, padre)
    local obj = Instance.new(clase)
    for k, v in pairs(props) do obj[k] = v end
    obj.Parent = padre
    return obj
end

local function Redondear(obj, radio)
    Crear("UICorner", {CornerRadius = radio or UDim.new(0, 8)}, obj)
end

local function Boton(props, padre)
    local b = Crear("TextButton", {
        BackgroundColor3 = AZUL, BorderSizePixel = 0, Font = Enum.Font.GothamBold,
        TextColor3 = BLANCO, TextSize = 15, AutoLocalize = false,
    }, padre)
    for k, v in pairs(props) do b[k] = v end
    Redondear(b)
    return b
end

local function Texto(padre, texto, props)
    local t = Crear("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.Gotham,
        Text = texto, TextColor3 = Color3.fromRGB(230, 230, 240), TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, padre)
    for k, v in pairs(props or {}) do t[k] = v end
    return t
end

local Gui = Crear("ScreenGui", {
    Name = "AimV8", ResetOnSpawn = false, IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PlayerGui)

local function PosicionPx(obj)
    local pantalla, p = Gui.AbsoluteSize, obj.Position
    return p.X.Scale * pantalla.X + p.X.Offset, p.Y.Scale * pantalla.Y + p.Y.Offset
end

-- Coloca un elemento sin dejar que se salga de la pantalla
local function Colocar(obj, x, y)
    local pantalla = Gui.AbsoluteSize
    obj.Position = UDim2.fromOffset(
        math.clamp(x, 0, math.max(0, pantalla.X - obj.Size.X.Offset)),
        math.clamp(y, 0, math.max(0, pantalla.Y - obj.Size.Y.Offset)))
end

-- Arrastre táctil / ratón. Devuelve una función: ¿el último toque fue arrastre?
local function Arrastre(asa, alIniciar, alMover)
    local activo, inicio
    local seMovio = false
    asa.Active = true
    asa.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        activo, inicio, seMovio = input, input.Position, false
        alIniciar()
        local conexion
        conexion = input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                activo = nil
                conexion:Disconnect()
            end
        end)
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not activo then return end
        if input == activo or (activo.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseMovement) then
            local d = input.Position - inicio
            if d.Magnitude > 8 then seMovio = true end -- margen para distinguir un toque
            if seMovio then alMover(d) end
        end
    end)
    return function() return seMovio end
end

local function Arrastrable(asa, marco)
    local x0, y0
    return Arrastre(asa,
        function() x0, y0 = PosicionPx(marco) end,
        function(d) Colocar(marco, x0 + d.X, y0 + d.Y) end)
end

-- ===== CÍRCULO =====
local Mira = Crear("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(Config.Radio * 2, Config.Radio * 2), BackgroundTransparency = 1,
}, Gui)
Redondear(Mira, UDim.new(1, 0))
local MiraStroke = Crear("UIStroke", {Thickness = 2, Color = BLANCO}, Mira)

-- ===== MENÚ CUADRADO =====
local MIN_LADO = 220
local lado = 300

local Menu = Crear("Frame", {
    Position = UDim2.new(0.5, -150, 0.1, 0), Size = UDim2.fromOffset(lado, lado),
    BackgroundColor3 = FONDO, BorderSizePixel = 0, Active = true,
}, Gui)
Redondear(Menu, UDim.new(0, 12))
Crear("UIStroke", {Thickness = 2, Color = AZUL}, Menu)

local function CambiarLado(nuevo)
    local pantalla = Gui.AbsoluteSize
    if pantalla.X == 0 then return end
    local maximo = math.min(pantalla.X, pantalla.Y) - 20
    lado = math.clamp(nuevo, math.min(MIN_LADO, maximo), maximo)
    Menu.Size = UDim2.fromOffset(lado, lado)
    Colocar(Menu, PosicionPx(Menu))
end

-- Cabecera (arrastra desde aquí para mover el menú)
local Cabecera = Crear("Frame", {
    Position = UDim2.fromOffset(8, 6), Size = UDim2.new(1, -16, 0, 34), BackgroundTransparency = 1,
}, Menu)
Texto(Cabecera, "🎯 AIM V8", {Font = Enum.Font.GothamBold, TextSize = 18})
local BtnMin = Boton({Text = "−", TextSize = 22, Size = UDim2.fromOffset(34, 34),
    Position = UDim2.new(1, -34, 0, 0)}, Cabecera)
Arrastrable(Cabecera, Menu)

-- Lista con scroll: nada queda fuera aunque el menú sea pequeño
local Lista = Crear("ScrollingFrame", {
    Position = UDim2.fromOffset(8, 46), Size = UDim2.new(1, -16, 1, -80),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5,
    CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollingDirection = Enum.ScrollingDirection.Y,
}, Menu)
Crear("UIListLayout", {Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder}, Lista)
Crear("UIPadding", {PaddingRight = UDim.new(0, 8)}, Lista)

-- Estado del objetivo (siempre visible)
local InfoTexto = Texto(Menu, "Objetivo: —", {
    Position = UDim2.new(0, 10, 1, -30), Size = UDim2.new(1, -50, 0, 26),
    TextSize = 13, TextColor3 = APAGADO, TextTruncate = Enum.TextTruncate.AtEnd,
})

-- Esquina para redimensionar
local Esquina = Boton({Text = "◢", TextSize = 18, Size = UDim2.fromOffset(32, 32),
    Position = UDim2.new(1, -34, 1, -34), BackgroundColor3 = GRIS}, Menu)
local ladoInicial = lado
Arrastre(Esquina,
    function() ladoInicial = lado end,
    function(d) CambiarLado(ladoInicial + (d.X + d.Y) / 2) end)

-- ===== BOTONES FLOTANTES =====
local BtnPower = Boton({Size = UDim2.fromOffset(70, 70), Position = UDim2.new(0.02, 0, 0.75, 0),
    TextSize = 28, ZIndex = 10}, Gui)
local function PintarPower()
    BtnPower.Text = Config.Activo and "✓" or "✗"
    BtnPower.BackgroundColor3 = Config.Activo and VERDE or ROJO
end
PintarPower()

local Mini = Boton({Text = "🎯", TextSize = 24, Size = UDim2.fromOffset(50, 50),
    Visible = false, ZIndex = 9}, Gui)

-- ===== CARPETAS Y CONTROLES =====
local orden = 0
local function Siguiente()
    orden = orden + 1
    return orden
end

local function Carpeta(nombre, abierta)
    local titulo = Boton({Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = CARPETA,
        TextXAlignment = Enum.TextXAlignment.Left, TextSize = 14, LayoutOrder = Siguiente()}, Lista)
    local contenido = Crear("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, Visible = abierta, LayoutOrder = Siguiente(),
    }, Lista)
    Crear("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, contenido)
    Crear("UIPadding", {PaddingLeft = UDim.new(0, 8)}, contenido)
    local function Pintar()
        titulo.Text = (contenido.Visible and "  ▼ 📂 " or "  ▶ 📁 ") .. nombre
    end
    titulo.Activated:Connect(function()
        contenido.Visible = not contenido.Visible
        Pintar()
    end)
    Pintar()
    return contenido
end

local function Fila(carpeta)
    return Crear("Frame", {
        Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, LayoutOrder = Siguiente(),
    }, carpeta)
end

local function Etiqueta(fila, texto)
    return Texto(fila, texto, {Size = UDim2.new(1, -76, 1, 0), TextWrapped = true})
end

local function Interruptor(carpeta, nombre, clave, alCambiar)
    local fila = Fila(carpeta)
    Etiqueta(fila, nombre)
    local b = Boton({Size = UDim2.fromOffset(70, 30), Position = UDim2.new(1, -70, 0, 2)}, fila)
    local function Pintar()
        b.Text = Config[clave] and "ON" or "OFF"
        b.BackgroundColor3 = Config[clave] and VERDE or GRIS
    end
    b.Activated:Connect(function()
        Config[clave] = not Config[clave]
        Target = nil
        Pintar()
        if alCambiar then alCambiar() end
    end)
    Pintar()
    return Pintar
end

local function Ajuste(carpeta, nombre, clave, paso, minimo, maximo, alCambiar)
    local fila = Fila(carpeta)
    local etiqueta = Etiqueta(fila, nombre .. ": " .. Config[clave])
    local function Cambiar(delta)
        Config[clave] = math.clamp(Config[clave] + delta, minimo, maximo)
        etiqueta.Text = nombre .. ": " .. Config[clave]
        if alCambiar then alCambiar() end
    end
    Boton({Text = "−", Size = UDim2.fromOffset(32, 30), Position = UDim2.new(1, -70, 0, 2)}, fila)
        .Activated:Connect(function() Cambiar(-paso) end)
    Boton({Text = "+", Size = UDim2.fromOffset(32, 30), Position = UDim2.new(1, -32, 0, 2)}, fila)
        .Activated:Connect(function() Cambiar(paso) end)
end

-- 📁 General
local General = Carpeta("General", true)
local PintarActivo = Interruptor(General, "Activado", "Activo", PintarPower)
Interruptor(General, "Revisar paredes", "RevisarParedes")

-- 📁 Objetivos
local Objetivos = Carpeta("Objetivos", false)
Interruptor(Objetivos, "Jugadores", "ObjetivosJugadores")
Interruptor(Objetivos, "NPCs", "ObjetivosNPCs")
Interruptor(Objetivos, "Solo enemigos", "SoloEnemigos")
Interruptor(Objetivos, "Ignorar sin equipo", "IgnorarSinEquipo")

-- 📁 Puntería
local Punteria = Carpeta("Puntería", false)
local filaParte = Fila(Punteria)
local botones = {}
local function PintarPartes()
    for nombre, b in pairs(botones) do
        b.BackgroundColor3 = Config.Parte == nombre and AZUL or GRIS
    end
end
for i, nombre in ipairs({"Cabeza", "Torso"}) do
    botones[nombre] = Boton({Text = nombre, Size = UDim2.new(0.5, -3, 1, 0),
        Position = UDim2.new((i - 1) * 0.5, (i - 1) * 3, 0, 0)}, filaParte)
    botones[nombre].Activated:Connect(function()
        Config.Parte = nombre
        Target = nil
        PintarPartes()
    end)
end
PintarPartes()
Ajuste(Punteria, "Fuerza", "Fuerza", 1, 1, 10)

-- 📁 Círculo y alcance
local Circulo = Carpeta("Círculo y alcance", false)
Interruptor(Circulo, "Mostrar círculo", "MostrarCirculo", function()
    Mira.Visible = Config.MostrarCirculo
end)
Ajuste(Circulo, "Radio", "Radio", 10, 20, 1000, function()
    Mira.Size = UDim2.fromOffset(Config.Radio * 2, Config.Radio * 2)
end)
Ajuste(Circulo, "Rango", "Rango", 50, 50, 99999)

-- ===== BOTÓN RÁPIDO, MINIMIZAR Y AJUSTE DE PANTALLA =====
local PowerSeArrastro = Arrastrable(BtnPower, BtnPower)
BtnPower.Activated:Connect(function()
    if PowerSeArrastro() then return end -- si lo moviste, no activa/desactiva
    Config.Activo = not Config.Activo
    Target = nil
    PintarPower()
    PintarActivo()
end)

local MiniSeArrastro = Arrastrable(Mini, Mini)
BtnMin.Activated:Connect(function()
    Menu.Visible, Mini.Visible = false, true
    Colocar(Mini, PosicionPx(Menu))
end)
Mini.Activated:Connect(function()
    if MiniSeArrastro() then return end
    Menu.Visible, Mini.Visible = true, false
    CambiarLado(lado)
end)

local function Reajustar()
    if Gui.AbsoluteSize.X == 0 then return end
    CambiarLado(lado)
    Colocar(BtnPower, PosicionPx(BtnPower))
    Colocar(Mini, PosicionPx(Mini))
end
Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(Reajustar)
task.defer(Reajustar)

-- ===== BUCLE PRINCIPAL =====
RunService:BindToRenderStep("AimV8", Enum.RenderPriority.Camera.Value + 1, function(dt)
    if not Gui.Parent then return end
    local camara = Workspace.CurrentCamera
    if not camara then return end

    local parte, modelo, jugador, tipo
    if Config.Activo then
        if Target then
            parte, _, modelo, jugador, tipo = Evaluar(Target)
            if not parte then
                Target = nil -- el objetivo ya no es válido (murió / cayó): se suelta al instante
            end
        end
        if not parte then
            Target = BuscarObjetivo()
            if Target then parte, _, modelo, jugador, tipo = Evaluar(Target) end
        end
    end

    if not parte then
        InfoTexto.Text = "Objetivo: —"
        InfoTexto.TextColor3 = APAGADO
        MiraStroke.Color = BLANCO
        return
    end

    local meta = CFrame.lookAt(camara.CFrame.Position, parte.Position)
    local alfa = Config.Fuerza >= 10 and 1 or 1 - math.exp(-Config.Fuerza * 3 * dt)
    camara.CFrame = camara.CFrame:Lerp(meta, alfa)

    local nombre, color, prefijo = modelo.Name, VERDE, "🤖 NPC: "
    if tipo == "Jugador" then
        nombre = jugador.DisplayName ~= "" and jugador.DisplayName or jugador.Name
        if Relacion(jugador) == true then
            color, prefijo = AZUL, "🛡 Aliado: "
        else
            color, prefijo = ROJO, "⚔ Enemigo: "
        end
    end
    InfoTexto.Text = prefijo .. nombre
    InfoTexto.TextColor3 = color
    MiraStroke.Color = color
end)
