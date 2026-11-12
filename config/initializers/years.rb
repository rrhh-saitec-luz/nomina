# Frozen_string_literal: true

YEARS = -> { Concepto.distinct.order(ANO: :desc).pluck(:ANO) }
