# Frozen_string_literal: true

# clase que permite obtener conceptos en la nomina
class Concepto < Pago
  self.table_name = 'nomina.hist_detalle_pago'
  def self.anos_disponibles
    Rails.cache.fetch('conceptos_anos_disponibles', expires_in: 24.hours) do
      distinct.order(ANO: :desc).pluck(:ANO)
    end
  end
end
