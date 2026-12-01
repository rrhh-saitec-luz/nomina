# frozen_string_literal: true

# Trabajo en segundo plano para generar la prenómina
class CreacionPrenominaJob < ApplicationJob
  queue_as :default

  def perform(filtros)
    cont = Contador.find(1)
    datos_vista = cargar_datos_estaticos

    iniciar_interfaz_progreso
    procesar_prenomina(filtros)

    cont.update!(valor: 1)
    actualizar_cuerpo_prenomina(fase: 1, contador: cont, datos: datos_vista)
    notificar_toast(tipo: 'notice', mensaje: '¡Prenómina generada exitosamente!')
  rescue StandardError => e
    manejar_error(e, cont, datos_vista)
  end

  private

  def cargar_datos_estaticos
    years = Rails.cache.fetch('conceptos_anos_disponibles', expires_in: 24.hours) do
      Concepto.distinct.order(ANO: :desc).pluck(:ANO)
    end

    { years:, nomina: NominaTipo.all.to_a, meses: MESES }
  end

  def iniciar_interfaz_progreso
    broadcast_reemplazo('boton_prenomina_contenedor', 'admins/parciales/generar_nomina_boton_procesando')
    broadcast_reemplazo('progreso_cargos_creacion', 'admins/parciales/barra_progreso',
                        { porcentaje: 0, procesados: 0, total: 100 })
  end

  def procesar_prenomina(filtros)
    HistoricoPago.generar_prenomina_en_segundo_plano(filtros) do |porcentaje, procesados, total|
      broadcast_reemplazo('progreso_cargos_creacion', 'admins/parciales/barra_progreso',
                          { porcentaje:, procesados:, total: })
    end
  end

  def actualizar_cuerpo_prenomina(fase:, contador:, datos:)
    broadcast_reemplazo('contenido_formulario_nomina', 'admins/parciales/cuerpo_prenomina', {
                          fase_actual: fase,
                          contador:,
                          years: datos[:years],
                          nomina: datos[:nomina],
                          meses: datos[:meses]
                        })
  end

  def manejar_error(error, contador, datos_vista)
    contador&.update!(valor: 0)
    HistoricoPago.delete_all
    Rails.logger.error "❌ FALLÓ Creación de Prenómina: #{error.message}"

    actualizar_cuerpo_prenomina(fase: 0, contador:, datos: datos_vista) if datos_vista
    notificar_toast(tipo: 'alert', mensaje: 'Ocurrió un error al generar la prenómina.')
  end

  def broadcast_reemplazo(target, partial, locals = {})
    Turbo::StreamsChannel.broadcast_replace_to('nomina_channel', target:, partial:, locals:)
  end

  def notificar_toast(tipo:, mensaje:)
    Turbo::StreamsChannel.broadcast_append_to(
      'nomina_channel',
      target: 'toast-container',
      partial: 'shared/toast_item',
      locals: { type: tipo, message: mensaje }
    )
  end
end
