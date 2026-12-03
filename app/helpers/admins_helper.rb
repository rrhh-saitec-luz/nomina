module AdminsHelper
  def config_estado_prenomina(fase)
    if fase >= 8
      {
        color_texto: 'text-danger',
        icono_header: 'bi-calendar-x-fill',
        borde_caja: 'border-danger border-opacity-15',
        icono_central: 'bi-shield-fill-check text-danger',
        titulo: 'Cierre de Período Consolidado',
        descripcion: 'La información fiscal de este mes ha sido migrada con éxito a <code>Concepto</code>. La tabla de trabajo ya puede ser vaciada de forma segura para abrir el ciclo del mes siguiente.'.html_safe,
        texto_boton: 'Vaciar Canal y Reabrir Sistema',
        confirmacion: "¿Desea vaciar el espacio de trabajo 'HistoricoPago' para dar inicio a un nuevo mes contable?",
        badge_clase: 'bg-danger-subtle text-danger border-danger',
        badge_icono: 'bi-lock-fill',
        badge_texto: 'Período Consolidado'
      }
    else
      {
        color_texto: 'text-success',
        icono_header: 'bi-play-circle-fill',
        borde_caja: 'border-warning border-opacity-15',
        icono_central: 'bi-exclamation-triangle-fill text-warning',
        titulo: 'Proceso de Prenómina Activo',
        descripcion: "El sistema detectó un cálculo base en la Fase #{fase}. Para inicializar un proceso de datos completamente nuevo, es necesario remover la actual de la memoria volátil.",
        texto_boton: 'Eliminar Prenómina Activa',
        confirmacion: '¿Está completamente seguro de eliminar la prenómina actual? Esta acción no se puede deshacer.',
        badge_clase: 'bg-warning-subtle border-warning text-dark',
        badge_icono: 'bi-hourglass-split',
        badge_texto: 'Esperando Reinicio'
      }
    end
  end
end

