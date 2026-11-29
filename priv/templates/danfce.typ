// DANFE NFC-e (model 65), 80 mm receipt: the manual of the DANFE NFC-e and the QR Code.
//
// A static template: the data comes as `data.json` (`danfe`: SefazDanfe.Nfce.Data, `qr`: the runs
// of dark modules of the QR Code), never as markup, so nothing in it can be read as Typst. The
// page is as wide as the paper and as long as its content.

#let doc = json("data.json")
#let d = doc.danfe
#let qr = doc.qr

#let canceled = d.canceled
#let homologation = d.homologation

#let g(value, ..keys) = {
  let current = value
  for key in keys.pos() {
    if current == none { return none }
    current = current.at(key, default: none)
  }
  current
}
#let t(value) = if value == none { "" } else if type(value) == int or type(value) == float { str(value) } else { value }
#let present(value) = value != none and value != ""

#set document(
  title: "DANFE NFC-e " + d.access_key,
  author: t(g(d, "emitter", "name")),
  keywords: ("DANFE", "NFC-e", d.access_key) + (if canceled { ("CANCELADA",) } else { () }) + (if homologation { ("SEM VALOR FISCAL",) } else { () }),
)
#set page(width: 80mm, height: auto, margin: (x: 3mm, y: 4mm))
#set text(font: "IBM Plex Sans", size: 7pt, lang: "pt", region: "br", hyphenate: false)
#set par(leading: 0.4em, spacing: 0pt, justify: false)

#let dashed = line(length: 100%, stroke: (paint: black, thickness: 0.4pt, dash: "dashed"))
#let separator = {
  v(1.2mm)
  dashed
  v(1.2mm)
}
#let centered(body) = align(center, body)
#let row(left, right, weight: "regular", size: 7pt) = grid(
  columns: (1fr, auto),
  column-gutter: 2mm,
  text(size: size, weight: weight, left),
  text(size: size, weight: weight, right),
)

// ---------------------------------------------------------------------------------------------
// banners

#if canceled {
  block(width: 100%, fill: rgb("#b00020"), inset: 1.2mm, centered(text(size: 8pt, weight: "bold", fill: white, [NFC-e CANCELADA])))
  v(1.5mm)
}
#if homologation {
  block(width: 100%, fill: rgb("#333333"), inset: 1.2mm, centered(text(size: 6.5pt, weight: "bold", fill: white, [EMITIDA EM AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL])))
  v(1.5mm)
}

// ---------------------------------------------------------------------------------------------
// emitter

#let emitter = g(d, "emitter")
#let address = g(emitter, "address")

#centered({
  text(size: 8.5pt, weight: "bold", t(g(emitter, "name")))
  linebreak()
  text(size: 6.5pt, [CNPJ: #t(g(emitter, "tax_id"))])
  if present(g(emitter, "state_registration")) {
    text(size: 6.5pt, [ · IE: #t(g(emitter, "state_registration"))])
  }
  if address != none {
    linebreak()
    text(size: 6.5pt, [#t(g(address, "street")) - #t(g(address, "district")) - #t(g(address, "city")) - #t(g(address, "state"))])
  }
  if present(g(emitter, "phone")) {
    linebreak()
    text(size: 6.5pt, [Fone: #t(g(emitter, "phone"))])
  }
})

#separator

#centered({
  text(size: 7.5pt, weight: "bold", [DANFE NFC-e - Documento Auxiliar da \ Nota Fiscal de Consumidor Eletrônica])
  linebreak()
  text(size: 6pt, [Não permite aproveitamento de crédito de ICMS])
})

#separator

// ---------------------------------------------------------------------------------------------
// items

#let item-size = 6.5pt

#grid(
  columns: (14mm, 1fr, 12mm, 10mm, 11mm),
  column-gutter: 1mm,
  row-gutter: 0.8mm,
  text(size: 5.8pt, weight: "bold", [CÓD.]),
  text(size: 5.8pt, weight: "bold", [DESCRIÇÃO]),
  align(right, text(size: 5.8pt, weight: "bold", [QTDE])),
  align(right, text(size: 5.8pt, weight: "bold", [V. UNIT.])),
  align(right, text(size: 5.8pt, weight: "bold", [V. TOTAL])),
  ..for item in d.items {
    (
      text(size: item-size, t(item.code)),
      {
        text(size: item-size, t(item.description))
        if present(item.additional_info) {
          linebreak()
          text(size: 5.5pt, item.additional_info)
        }
      },
      align(right, text(size: item-size, t(item.quantity) + " " + t(item.unit))),
      align(right, text(size: item-size, t(item.unit_price))),
      align(right, text(size: item-size, t(item.amount))),
    )
  }
)

#separator

// ---------------------------------------------------------------------------------------------
// totals and payments

#let totals = d.totals

#row([Qtde. total de itens], t(totals.items_count))
#if present(totals.discount_amount) or present(totals.other_amount) {
  v(0.6mm)
  row([Valor total R\$], t(totals.products_amount))
}
#if present(totals.discount_amount) {
  v(0.6mm)
  row([Desconto R\$], "-" + t(totals.discount_amount))
}
#if present(totals.other_amount) {
  v(0.6mm)
  row([Acréscimos R\$], t(totals.other_amount))
}
#v(0.8mm)
#row([Valor a pagar R\$], t(totals.document_amount), weight: "bold", size: 8.5pt)

#v(1.2mm)
#row([FORMA DE PAGAMENTO], [VALOR PAGO R\$], weight: "bold", size: 6pt)
#for payment in d.payments {
  v(0.6mm)
  row(t(payment.method), t(payment.amount))
}
#if present(d.change_amount) {
  v(0.6mm)
  row([Troco R\$], t(d.change_amount))
}

#if present(totals.approximate_taxes_amount) {
  v(1.2mm)
  text(size: 6pt, [Tributos totais incidentes (Lei Federal 12.741/2012): R\$ #t(totals.approximate_taxes_amount)])
}

#separator

// ---------------------------------------------------------------------------------------------
// the access key and the consultation

#centered({
  text(size: 6.5pt, weight: "bold", [Consulte pela Chave de Acesso em])
  linebreak()
  text(size: 6pt, t(d.consultation_url))
  v(1mm)
  text(size: 6.5pt, weight: "bold", [CHAVE DE ACESSO])
  linebreak()
  text(size: 6.5pt, t(d.access_key_formatted))
})

#separator

// ---------------------------------------------------------------------------------------------
// the consumer

#let consumer = d.consumer
#centered({
  text(size: 6.5pt, weight: "bold", if consumer == none { [CONSUMIDOR NÃO IDENTIFICADO] } else { [CONSUMIDOR] })
  if consumer != none {
    if present(g(consumer, "tax_id")) {
      linebreak()
      text(size: 6.5pt, [#t(g(consumer, "tax_id_kind")): #t(g(consumer, "tax_id"))])
    }
    if present(g(consumer, "name")) and not homologation {
      linebreak()
      text(size: 6.5pt, t(g(consumer, "name")))
    }
    let consumer-address = g(consumer, "address")
    if consumer-address != none and present(g(consumer-address, "street")) {
      linebreak()
      text(size: 6pt, [#t(g(consumer-address, "street")) - #t(g(consumer-address, "district")) - #t(g(consumer-address, "city")) - #t(g(consumer-address, "state"))])
    }
  }
})

#v(1.2mm)

#centered({
  text(size: 7pt, weight: "bold", [NFC-e nº #t(d.number) Série #t(d.series)])
  linebreak()
  text(size: 6.5pt, [Emissão #t(d.issued_at)])
  if d.protocol != none {
    linebreak()
    text(size: 6.5pt, [Protocolo de autorização: #t(d.protocol.number)])
    if present(d.protocol.authorized_at) {
      linebreak()
      text(size: 6.5pt, [Data de autorização: #t(d.protocol.authorized_at)])
    }
  }
})

// ---------------------------------------------------------------------------------------------
// the QR Code: drawn from the runs of dark modules, 36 mm wide inside its quiet zone

#if qr != none {
  let size = 36mm
  let module = size / qr.size
  v(2mm)
  align(center, block(
    width: size + 8mm,
    height: size + 8mm,
    inset: 4mm,
    {
      for run in qr.runs {
        place(top + left, dx: run.at(1) * module, dy: run.at(0) * module, rect(width: run.at(2) * module + 0.02mm, height: module + 0.02mm, fill: black, stroke: none))
      }
    },
  ))
}

// ---------------------------------------------------------------------------------------------
// additional information

#let extra = g(d, "additional_info")
#if extra != none and (present(g(extra, "taxpayer")) or present(g(extra, "fisco"))) {
  separator
  text(size: 6pt, weight: "bold", [INFORMAÇÕES ADICIONAIS])
  linebreak()
  text(size: 6pt, t(g(extra, "taxpayer")))
  if present(g(extra, "fisco")) {
    linebreak()
    text(size: 6pt, t(g(extra, "fisco")))
  }
}
