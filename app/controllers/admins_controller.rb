# Frozen_string_literal: true

require 'activerecord-import'
require 'date'

# Todas las opciones de administrador
class AdminsController < ApplicationController
  include Constantes
  include AdminConcerns
  def index; end

  def generar_nomina
    @contador = contador_depurar
    @meses = MESES
    @years =  cache_years
    @nomina = cache_nomina
  end

  def prenomina
    parametros = { year: params[:year],
                   month: params[:month],
                   tpn: params[:tpn],
                   tpns: params[:tpns] }
    hay_registros = filtrar(parametros)
    comprobar_registros(hay_registros, parametros)
  end

  def modificar_prenomina
    @cont_val = contador_depurar.valor
    @meses = MESES
    render partial: 'admins/parciales/modificar_prenomina', formats: [:html]
  end

  def destruir_prenomina
    reseteo_tablas
    reiniciar_contador(contador_depurar)
    @contador = contador_depurar
    @meses = MESES
    @years = cache_years
    @nomina = cache_nomina
    render :generar_nomina
  end

  def sincronizar
    tipo = case params[:tipo]
           when 'multiple'  then :multiple
           when 'inactivos' then :inactivos
           else :unicos
           end
    SincronizacionJob.perform_later(tipo)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.replace("contenedor_boton_#{tipo}",
                               partial: 'admins/parciales/boton_deshabilitado',
                               locals: { tipo: tipo }),

          turbo_stream.replace("progreso_cargos_#{tipo}",
                               partial: 'admins/parciales/barra_progreso_cargos',
                               locals: { porcentaje: 0, procesados: 0, total: 100, tipo: tipo })
        ]
      end
    end
  end

  # Metodo para renderizar vista de depurar nomina
  def depurar
    contador = contador_depurar.valor.to_i
    render partial: 'admins/parciales/depurar', locals: { cont: contador }
  end

  # Métodos para actualizar trabajadores activos en la prenomina
  def actualizar_activos
    trabajador_activo = activos
    cargo_activo = cargos_en_nomina
    actualizar_cargos(trabajador_activo, cargo_activo)
    sumar_contador(contador_depurar)
    depurar
  end

  def verificar_cargos_multiples
    cedulas_con_error = SyncError.pluck(:ce_trabajador)
    @datos_locales  = HistoricoPago.where(ce_trabajador: cedulas_con_error)
                                   .select(:ce_trabajador, :co_ubicacion, :tipopersonal)
                                   .distinct
                                   .group_by(&:ce_trabajador)
    @datos_externos = Admon.where(ce_trabajador: cedulas_con_error, edo_cargo: %w[A P])
                           .where.not(tipopersonal: '110205')
                           .group_by(&:ce_trabajador)
    render partial: 'admins/parciales/multiples'
  end

  def editar_cargo_multiple
    @cedula = params[:cedula]
    @co_ubicacion_actual = params[:co_ubicacion_actual]
    @tipopersonal_actual = params[:tipopersonal_actual]
    @cargo_muestra = HistoricoPago.find_by(
      ce_trabajador: @cedula,
      co_ubicacion: @co_ubicacion_actual,
      tipopersonal: @tipopersonal_actual
    )
    if @cargo_muestra.nil?
      redirect_to depurar_admins_path, alert: 'No se encontraron registros locales para este cargo.'
    end
  end

  def actualizar_cargo_multiple
    @cedula = params[:cedula]
    @co_ubicacion_actual = params[:co_ubicacion_actual]
    @tipopersonal_actual = params[:tipopersonal_actual]

    # Capturamos el lote de todos los conceptos del trabajador en ese cargo específico
    @conceptos = HistoricoPago.where(
      ce_trabajador: @cedula,
      co_ubicacion: @co_ubicacion_actual,
      tipopersonal: @tipopersonal_actual
    )

    # Ejecutamos la actualización masiva de la llave compuesta
    if @conceptos.update_all(
      co_ubicacion: params[:nuevo_co_ubicacion],
      tipopersonal: params[:nuevo_tipopersonal]
    )
      respond_to do |format|
        # Redirección con estatus :see_other para que Turbo actualice el frame de la tabla
        format.html { redirect_to depurar_admins_path, status: :see_other, notice: 'Cargo y conceptos actualizados.' }
      end
    else
      flash.now[:alert] = 'No se pudieron actualizar los registros.'
      render :editar_cargo_multiple, status: :unprocessable_entity
    end
  end

  def detalles
    @tipo = params[:tipo].to_i
    @nombre = Admon.where(ce_trabajador: params[:cedula]).first.nombres
    @detallado = if @tipo.eql?(1)
                   buscar_en_admon
                 else
                   buscar_en_historico
                 end
  end

  def editar_prenomina
    conceptos = buscar_en_historico_todos
    conceptos.update_all(CO_UBICACION: params[:nueva_ubicacion],
                         TIPOPERSONAL: params[:nuevo_tipo])
    multiples = Multiple.all.map(&:ce_trabajador).uniq
    prenomina_actual = buscar_prenomina_actual(multiples)
    @cargos_prenomina = colectar_cargos_prenomina(prenomina_actual)
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to vcm_admins_path }
    end
  end

  def antiguedades
    @fecha = HistoricoPago.first&.FE_NOMINA
    @contador = contador_depurar.valor
  end

  def suma_de_asignaciones
    f_nomina = params[:fe_nomina].to_date.beginning_of_month
    procesar_asignaciones(f_nomina)
  end

  def eliminar_antiguedades
    contador_depurar.update(valor: 5)
    HistoricoPago.delete_by(CO_CONCEPTO: %w[A223 A029 A436])

    redirect_to antiguedades_admins_path
  end

  def adelanto
    @contador = contador_depurar.valor
  end

  def calcular_anticipos
    CalcularAnticiposJob.perform_later
    head :ok
  end

  def cerrar_nomina
    @cont_val = contador_depurar.valor # Usamos tu contador de fases
    render partial: 'admins/parciales/controlador_cierre', formats: [:html]
  end

  def procesar_cierre
    CierreNominaJob.perform_later
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          # Reemplaza el botón por el estado procesando verde corporativo
          turbo_stream.replace('contenedor_boton_cierre',
                               partial: 'admins/parciales/cierre_boton_procesando'),
          # Prepara la barra de progreso unificada en 0%
          turbo_stream.replace('progreso_cierre',
                               partial: 'admins/parciales/barra_progreso_cierre',
                               locals: { porcentaje: 0, procesados: 0, total: 100 })
        ]
      end
    end
  end

  private

  def filtrar(parametros)
    Concepto.where(ANO: parametros[:year],
                   MES: parametros[:month],
                   TIPO_NOMINA: parametros[:tpn],
                   TIPO_NOMINA_ESPECIFICA: parametros[:tpns])
            .where.not(CO_CONCEPTO: %w[X500 A029 A223 A436])
            .exists?
  end

  def comprobar_registros(registros, parametros)
    if !registros
      redirec_to generar_nomina_admins_path, alert: 'Busqueda sin resultados.'
    else
      CreacionPrenominaJob.perform_later(parametros)
      head :ok
    end
  end

  def cache_years
    Rails.cache
         .fetch('conceptos_anos_disponibles',
                expires_in: 24.hours) do
      Concepto.distinct.order(ANO: :desc).pluck(:ANO)
    end
  end

  def cache_nomina
    Rails.cache.fetch('nomina_disponibles', expires_in: 24.hours) do
      NominaTipo.all
    end
  end

  def reseteo_tablas
    HistoricoPago.delete_all
    Multiple.delete_all
    SyncError.delete_all
  end

  def procesar_asignaciones(f_nomina)
    CalcularAntiguedadesJob.perform_later(f_nomina.to_s, 'a')
    head :ok
  end

  # rubocop:disable Metrics/MethodLength, Metrics/ParameterLists
  def atributos_calculados(concepto, f_nomina, idx, servicio, monto, ahora, tipo)
    {
      ce_beneficiario: '',
      co_concepto: concepto.first,
      descripcion_co: concepto.last,
      in_nomina: tipo.to_s,
      indicpago: INDP,
      estatus_concepto: ESTATUS,
      fe_nomina: f_nomina,
      fe_efectiva: f_nomina,
      status_deduccion: DEDUCCION,
      mo_concep: monto,
      mo_saldo: servicio,
      status_deduc: '',
      tipo_nomina: TIPO,
      tipo_nomina_especifica: TIPO,
      ano: f_nomina.year,
      mes: f_nomina.month,
      indice_concepto: idx,
      created_at: ahora,
      updated_at: ahora
    }
  end
  # rubocop:enable Metrics/MethodLength, Metrics/ParameterLists

  def actualizar_cargos(trab_act, cargos_act)
    actualizar = trab_act.select { |c| c unless cargos_act.include?(c) }.uniq
    candidatos_actualizar = actualizar.map(&:first).uniq
    verificar_cargos_activos = verif_cargos(candidatos_actualizar)
    car_mul_car(verificar_cargos_activos)
  end

  def verif_cargos(candidatos_actualizar)
    Admon.where(ce_trabajador: candidatos_actualizar, edo_cargo: %w[A P])
         .where.not(tipopersonal: '110205').map(&:ce_trabajador)
  end

  def car_mul_car(vca)
    trab_cargo_multiple = []
    trab_cargo = []
    vca.each do |t|
      trab_cargo.include?(t) and trab_cargo_multiple << t or trab_cargo << t
    end
    crear_cargos_multiples(trab_cargo_multiple.uniq)
    actualizar_trabajador_cargo_unico(trab_cargo, trab_cargo_multiple.uniq)
  end

  def actualizar_trabajador_cargo_unico(trc, trcm)
    trcu = trc.select { |t| t unless trcm.include?(t) }
    actualiza_trcu(trcu)
  end

  def actualiza_trcu(trcu)
    trcu.each do |t|
      actualizables = Admon.where(ce_trabajador: t, edo_cargo: %w[A P])
                           .where.not(tipopersonal: '110205')
      actualizables.each do |worker|
        HistoricoPago.where(CE_TRABAJADOR: worker.ce_trabajador)
                     .update(CO_UBICACION: worker.co_ubicacion,
                             TIPOPERSONAL: worker.tipopersonal,
                             DESCRIPCION_TP: worker.descripcion_tp)
      end
    end
  end

  def borrar_inactivos(inactivos, cargos)
    borrar = inactivos.select { |c| c if cargos.include?(c) }
    borrar.map { |r| HistoricoPago.where(CE_TRABAJADOR: r[0], CO_UBICACION: r[1], TIPOPERSONAL: r[2]).delete_all }
    sumar_contador(contador_depurar)
    depurar
  end
end
