# frozen_string_literal: true

# Trabajo en segundo plano para ejecutar la sincronización y depuración de cargos
class SincronizacionJob < ApplicationJob
  queue_as :default

  CONFIG_SINCRONIZACION = {
    unicos: { metodo: :sincronizar_cargos_unicos, exito: 3, rescate: 2, label: 'cargos únicos' },
    multiple: { metodo: :detectar_inconsistencias_multiples, exito: 4, rescate: 3, label: 'inconsistencias múltiples' },
    inactivos: { metodo: :depurar_trabajadores_inactivos, exito: 5, rescate: 4, label: 'trabajadores inactivos' }
  }.freeze

  def perform(tipo)
    cont = Contador.find(1)
    config = CONFIG_SINCRONIZACION.fetch(tipo)

    HistoricoPago.public_send(config[:metodo], tipo)
    HistoricoPago.barra_progreso_cargos_final(tipo)
    cont.update!(valor: config[:exito])

    notificar_toast(tipo: 'notice', mensaje: "Sincronización de #{config[:label]} completada con éxito.")
  rescue StandardError => e
    manejar_error(e, cont, tipo)
  end

  private

  def manejar_error(error, contador, tipo)
    config = CONFIG_SINCRONIZACION[tipo]
    contador&.update(valor: config[:rescate]) if config
    Rails.logger.error "❌ FALLÓ Sincronización (#{tipo}): #{error.message}"

    notificar_toast(tipo: 'alert', mensaje: "Ocurrió un error al sincronizar #{config ? config[:label] : tipo}.")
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
