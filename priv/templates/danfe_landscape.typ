// DANFE of the NF-e (model 55), landscape (tpImp 2): MOC Anexo II.
//
// A4 on its side with the canhoto (receipt stub) on the left, vertical, on the first page only.
//
// A static template: the data comes as `data.json` (`danfe`: SefazDanfe.Nfe.Data, `barcode`: the
// bars of the Code 128C of the access key), never as markup, so nothing in it can be read as Typst.

#let doc = json("data.json")
#let d = doc.danfe
#let bars = doc.barcode.bars
#let module = 0.3mm

#let canceled = d.canceled
#let homologation = d.homologation

// the emitter's logo: a virtual file read as bytes, drawn in a fixed box (never part of the markup)
#let logo = doc.at("logo", default: none)
#let logo-image(width, height) = image(read("logo", encoding: none), format: logo, width: width, height: height, fit: "contain")

// MOC Anexo II: the contingency notice by tpEmis (2 FS-IA and 5 FS-DA, 4 EPEC); SVC (6, 7) prints as normal
// (the dhCont / xJust line of the additional data still prints). FS-IA and FS-DA also print the second
// barcode "DADOS DA NF-E" (MOC 7 Anexo II 2.9.2): campo 1 below the access key, campo 2 in the protocol box.
#let code = d.at("contingency_code", default: none)
#let code-bars = doc.at("contingency_barcode", default: none)
#let epec = d.emission_type == 4
#let notice = if d.emission_type == 2 or d.emission_type == 5 {
  "DANFE EM CONTINGÊNCIA - IMPRESSO EM DECORRÊNCIA DE PROBLEMAS TÉCNICOS"
} else if epec {
  "DANFE impresso em contingência - EPEC regularmente recebida pela Receita Federal do Brasil"
} else { none }

// ---------------------------------------------------------------------------------------------
// helpers

#let g(value, ..keys) = {
  let current = value
  for key in keys.pos() {
    if current == none { return none }
    current = current.at(key, default: none)
  }
  current
}
#let t(value) = if value == none { "" } else if type(value) == int or type(value) == float { str(value) } else { value }
#let join(parts, separator) = parts.filter(p => p != none and p != "").join(separator)
// A value that may break anywhere, only when it does not fit its narrow column (a long code or number).
#let anywhere(value, width, size) = context {
  let plain = t(value)
  if measure(text(size: size, plain)).width > width - 2mm { plain.clusters().join(sym.zws) } else { plain }
}

#let rule = 0.5pt + black
#let label-size = 4.6pt
#let value-size = 7.5pt

#let cell(label, value, size: value-size, align: left, weight: "bold") = block(
  width: 100%,
  height: 100%,
  inset: (x: 1.1mm, y: 0.6mm),
  {
    set std.align(align)
    text(size: label-size, upper(label))
    linebreak()
    text(size: size, weight: weight, t(value))
  },
)

#let title(body) = block(
  above: 1.6mm,
  below: 0.5mm,
  text(size: 5.5pt, weight: "bold", upper(body)),
)

#let fields(columns, height, ..cells) = grid(
  columns: columns,
  rows: height,
  stroke: rule,
  ..cells,
)

// A block with a minimum height that grows with its text.
#let at-least(height, body) = layout(size => context {
  let natural = measure(width: size.width, body).height
  block(width: 100%, height: calc.max(height, natural), body)
})

// ---------------------------------------------------------------------------------------------
// document

#set document(
  title: "DANFE " + d.access_key,
  author: t(g(d, "emitter", "name")),
  keywords: ("DANFE", "NF-e", d.access_key) + (if canceled { ("CANCELADA",) } else { () }) + (if homologation { ("SEM VALOR FISCAL",) } else { () }),
)
#set text(font: "IBM Plex Sans", size: 7pt, lang: "pt", region: "br", hyphenate: false)
#set par(leading: 0.35em, spacing: 0pt, justify: false)

#let banner-height = (if canceled or homologation { 5mm } else { 0mm }) + (if notice != none { 5mm } else { 0mm })
#let header-height = banner-height + 27mm + 8mm + 8mm
#let stub-width = 14mm
#let left-margin = 22mm
#let page-height = 210mm
#let top-margin = 5mm + header-height + 1.5mm
#let content-height = page-height - 5mm - 5mm

// ---------------------------------------------------------------------------------------------
// canhoto (the receipt stub): vertical, on the left of the first page only, read from the bottom up

#let stub() = {
  let recipient = g(d, "recipient")
  // laid out lying down (as long as the page is tall) and then stood up
  place(top + left, dx: -(left-margin - 5mm), dy: content-height, rotate(-90deg, origin: top + left, reflow: false,
    block(width: content-height, height: stub-width, stroke: rule, inset: 0pt,
      grid(
        columns: (40mm, 1fr, 30mm),
        rows: (8mm, 1fr),
        stroke: rule,
        grid.cell(colspan: 2, inset: (x: 1.1mm, y: 0.6mm), text(size: 5.2pt)[
          RECEBEMOS DE #text(weight: "bold", t(g(d, "emitter", "name"))) OS PRODUTOS E/OU SERVIÇOS CONSTANTES DA NOTA FISCAL ELETRÔNICA INDICADA AO LADO.
          EMISSÃO: #t(d.issued_on) · VALOR TOTAL: R\$ #t(g(d, "totals", "document_amount")) · DESTINATÁRIO: #t(g(recipient, "name"))
        ]),
        grid.cell(rowspan: 2, inset: 1mm, align(center + horizon, {
          text(size: 9pt, weight: "bold")[NF-e]
          linebreak()
          text(size: 7pt, weight: "bold")[Nº #d.number]
          linebreak()
          text(size: 7pt, weight: "bold")[Série #d.series]
        })),
        cell("Data de recebimento", ""),
        cell("Identificação e assinatura do recebedor", ""),
      ),
    ),
  ))
  // the cut line, between the stub and the DANFE
  place(top + left, dx: -(left-margin - 5mm - stub-width - 1.2mm), dy: 0mm, line(angle: 90deg, length: content-height, stroke: (paint: black, thickness: 0.4pt, dash: "dashed")))
}

// ---------------------------------------------------------------------------------------------
// the header block, on every page

#let barcode() = {
  let modules = doc.barcode.modules
  block(width: (modules + 20) * module, height: 13mm, breakable: false, {
    for bar in bars {
      place(top + left, dx: (bar.at(0) + 10) * module, rect(width: bar.at(1) * module, height: 100%, fill: black, stroke: none))
    }
  })
}

#let code-barcode() = {
  let modules = code-bars.modules
  block(width: (modules + 20) * module, height: 6.5mm, breakable: false, {
    for bar in code-bars.bars {
      place(top + left, dx: (bar.at(0) + 10) * module, rect(width: bar.at(1) * module, height: 100%, fill: black, stroke: none))
    }
  })
}

#let header-block() = {
  let emitter = g(d, "emitter")
  let address = g(emitter, "address")
  let banner = ()
  if canceled { banner.push("NF-e CANCELADA") }
  if homologation { banner.push("AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL") }

  block(width: 100%, height: header-height, breakable: false, {
    if banner.len() > 0 {
      block(width: 100%, height: 5mm, fill: if canceled { rgb("#b00020") } else { rgb("#333333") }, align(center + horizon, text(size: 7.5pt, weight: "bold", fill: white, banner.join(" · "))))
    }
    if notice != none {
      block(width: 100%, height: 5mm, fill: rgb("#8a4b00"), align(center + horizon, text(size: 6.8pt, weight: "bold", fill: white, notice)))
    }
    grid(
      columns: (82mm, 50mm, 1fr),
      rows: 27mm,
      stroke: rule,
      // emitter
      block(width: 100%, height: 100%, inset: 1.5mm, {
        let identity = align(center + horizon, {
          text(size: 9.5pt, weight: "bold", t(g(emitter, "name")))
          linebreak()
          set text(size: 7pt)
          t(g(address, "street"))
          linebreak()
          join((g(address, "district"), if g(address, "zip") != none { "CEP " + g(address, "zip") }), " - ")
          linebreak()
          join((g(address, "city"), g(address, "state")), " - ")
          if g(emitter, "phone") != none {
            linebreak()
            [Fone: #g(emitter, "phone")]
          }
        })
        if logo == none { identity } else {
          grid(columns: (22mm, 1fr), column-gutter: 1.5mm, rows: 100%, align(center + horizon, logo-image(22mm, 22mm)), identity)
        }
      }),
      // DANFE
      block(width: 100%, height: 100%, inset: 1.2mm, align(center, {
        text(size: 13pt, weight: "bold")[DANFE]
        linebreak()
        text(size: 5.8pt)[Documento Auxiliar da Nota Fiscal Eletrônica]
        v(0.8mm)
        grid(
          columns: (1fr, 6mm),
          align: (left + horizon, center + horizon),
          column-gutter: 1mm,
          text(size: 5.8pt)[0 - ENTRADA \ 1 - SAÍDA],
          block(width: 6mm, height: 6mm, stroke: rule, align(center + horizon, text(size: 9pt, weight: "bold", t(g(d, "operation_type"))))),
        )
        v(0.8mm)
        text(size: 7.5pt, weight: "bold")[Nº #d.number · Série #d.series]
        linebreak()
        context text(size: 7pt, weight: "bold")[Folha #counter(page).get().first()/#counter(page).final().first()]
      })),
      // barcode and key
      block(width: 100%, height: 100%, inset: (x: 0.5mm, y: 1mm), {
        align(center, barcode())
        v(0.8mm)
        block(width: 100%, inset: (x: 1mm), {
          block(width: 100%, below: 0.6mm, text(size: label-size)[CHAVE DE ACESSO])
          block(width: 100%, align(center, text(size: 7.5pt, weight: "bold", t(d.access_key_formatted))))
        })
        v(0.6mm)
        if code != none and code-bars != none {
          align(center, code-barcode())
        } else {
          block(width: 100%, align(center, text(size: 5.5pt)[Consulta de autenticidade no portal nacional da NF-e \ www.nfe.fazenda.gov.br/portal ou no site da Sefaz Autorizadora]))
        }
      }),
    )
    fields(
      (3fr, 1fr),
      8mm,
      cell("Natureza da operação", g(d, "operation_nature")),
      if code != none {
        cell("Dados da NF-e", code.formatted, size: 5.6pt, align: center)
      } else {
        cell(if epec { "Protocolo de autorização do EPEC" } else { "Protocolo de autorização de uso" }, g(d, "protocol", "text"), align: center)
      },
    )
    fields(
      (1fr, 1fr, 1fr),
      8mm,
      cell("Inscrição estadual", g(emitter, "state_registration")),
      cell("Inscrição estadual do substituto tributário", g(emitter, "substitute_state_registration")),
      cell("CNPJ", g(emitter, "tax_id")),
    )
  })
}

#set page(
  paper: "a4",
  flipped: true,
  margin: (top: top-margin, bottom: 8mm, left: left-margin, right: 5mm),
  header-ascent: 0pt,
  header: context {
    let first = counter(page).get().first() == 1
    place(top + left, dy: 5mm, {
      if first { stub() }
      header-block()
    })
  },
  background: {
    if canceled {
      place(center + horizon, dy: if homologation { -30mm } else { 0mm }, rotate(-25deg, text(size: 78pt, weight: "bold", fill: rgb("#cc0000").transparentize(80%), "CANCELADA")))
    }
    if homologation {
      place(center + horizon, dy: if canceled { 30mm } else { 0mm }, rotate(-25deg, text(size: 50pt, weight: "bold", fill: rgb("#555555").transparentize(80%), "SEM VALOR FISCAL")))
    }
  },
)

// ---------------------------------------------------------------------------------------------
// recipient

#let recipient = g(d, "recipient")
#let r-address = g(recipient, "address")

#title[Destinatário / Remetente]
#fields(
  (5fr, 2fr, 1.5fr),
  7mm,
  cell("Nome / Razão social", g(recipient, "name")),
  cell("CNPJ / CPF", g(recipient, "tax_id")),
  cell("Data da emissão", d.issued_on, align: center),
)
#fields(
  (4fr, 2fr, 1fr, 1.4fr),
  7mm,
  cell("Endereço", g(r-address, "street")),
  cell("Bairro / Distrito", g(r-address, "district")),
  cell("CEP", g(r-address, "zip"), align: center),
  cell("Data da saída / entrada", d.departure_on, align: center),
)
#fields(
  (3fr, 1.6fr, 0.5fr, 1.7fr, 1.3fr),
  7mm,
  cell("Município", g(r-address, "city")),
  cell("Fone / Fax", g(recipient, "phone")),
  cell("UF", g(r-address, "state"), align: center),
  cell("Inscrição estadual", g(recipient, "state_registration")),
  cell("Hora da saída", d.departure_time, align: center),
)

// ---------------------------------------------------------------------------------------------
// fatura / duplicatas

#let billing = g(d, "billing")
#let installments = if billing == none { () } else { billing.installments }
#let invoice = g(billing, "invoice")

#if installments.len() > 0 or invoice != none [
  #title[Fatura / Duplicatas]
  #let items = ()
  #if invoice != none {
    items.push(cell("Fatura: nº · valor", join((t(g(invoice, "number")), "R$ " + t(g(invoice, "net_amount"))), " · "), weight: "regular"))
  }
  #for dup in installments {
    items.push(cell("Duplicata: nº · vencimento · valor", [#t(dup.number) · #t(dup.due_on) · R\$ #t(dup.amount)], weight: "regular"))
  }
  #grid(columns: (1fr,) * 6, rows: 7mm, stroke: rule, ..items)
]

// ---------------------------------------------------------------------------------------------
// tax calculation

#let totals = g(d, "totals")
#let reform = g(totals, "ibs_cbs_is")

#title[Cálculo do imposto]
#fields(
  (1fr,) * 8,
  7mm,
  cell("Base de cálculo do ICMS", g(totals, "icms_base"), align: right),
  cell("Valor do ICMS", g(totals, "icms_amount"), align: right),
  cell("Base de cálculo do ICMS ST", g(totals, "icms_st_base"), align: right),
  cell("Valor do ICMS ST", g(totals, "icms_st_amount"), align: right),
  cell("Valor total dos produtos", g(totals, "products_amount"), align: right),
  cell("Valor do frete", g(totals, "freight_amount"), align: right),
  cell("Valor do seguro", g(totals, "insurance_amount"), align: right),
  cell("Desconto", g(totals, "discount_amount"), align: right),
)
// the second row has eight columns too: with the reform totals each field is one column wide,
// without them the three fields share the row
#let span = if reform == none { (3, 3, 2) } else { (1, 1, 1) }
#fields(
  (1fr,) * 8,
  7mm,
  grid.cell(colspan: span.at(0), cell("Outras despesas acessórias", g(totals, "other_expenses_amount"), align: right)),
  grid.cell(colspan: span.at(1), cell("Valor do IPI", g(totals, "ipi_amount"), align: right)),
  grid.cell(colspan: span.at(2), cell("Valor total da nota", g(totals, "document_amount"), align: right)),
  ..if reform != none {
    (
      cell("Base de cálculo IBS/CBS", g(reform, "ibs_cbs_base"), align: right),
      cell("Valor total do IBS", g(reform, "ibs_amount"), align: right),
      cell("Valor total da CBS", g(reform, "cbs_amount"), align: right),
      cell("Valor total do IS", g(reform, "is_amount"), align: right),
      cell("Total da NF-e (c/ IBS/CBS/IS)", g(reform, "document_amount"), align: right),
    )
  } else { () },
)

// ---------------------------------------------------------------------------------------------
// transport

#let transport = g(d, "transport")
#let carrier = g(transport, "carrier")
#let vehicle = g(transport, "vehicle")
#let volumes = if transport == none { () } else { transport.volumes }

#title[Transportador / Volumes transportados]
#fields(
  (4fr, 2.4fr, 1.6fr, 1.7fr, 0.7fr, 2.8fr),
  7mm,
  cell("Nome / Razão social", g(carrier, "name")),
  cell("Frete", g(transport, "freight_mode")),
  cell("Código ANTT", g(vehicle, "rntc")),
  cell("Placa do veículo", g(vehicle, "plate")),
  cell("UF", g(vehicle, "state"), align: center),
  cell("CNPJ / CPF", g(carrier, "tax_id")),
)
#fields(
  (4fr, 2.6fr, 0.5fr, 1.6fr),
  7mm,
  cell("Endereço", g(carrier, "address")),
  cell("Município", g(carrier, "city")),
  cell("UF", g(carrier, "state"), align: center),
  cell("Inscrição estadual", g(carrier, "state_registration")),
)
#for volume in if volumes.len() > 0 { volumes } else { (none,) } {
  fields(
    (1.2fr, 2fr, 1.7fr, 1.3fr, 1fr, 1fr),
    7mm,
    cell("Quantidade", g(volume, "quantity")),
    cell("Espécie", g(volume, "species")),
    cell("Marca", g(volume, "brand")),
    cell("Numeração", g(volume, "number")),
    cell("Peso bruto", g(volume, "gross_weight"), align: right),
    cell("Peso líquido", g(volume, "net_weight"), align: right),
  )
}

// ---------------------------------------------------------------------------------------------
// products and services

#title[Dados dos produtos / serviços]

#let head(body, align: center) = table.cell(align: align + horizon, fill: luma(235), text(size: 5pt, weight: "bold", body))
#let item-cell(body, align: left) = table.cell(align: align + top, text(size: 6pt, body))
#let item-columns = (22mm, 78mm, 15mm, 10mm, 10mm, 8mm, 16mm, 17mm, 18mm, 14mm, 16mm, 14mm, 12mm, 10mm, 10mm)
#let item-value(value, column, align: left) = item-cell(anywhere(value, item-columns.at(column), 6pt), align: align)

#set table(stroke: 0.4pt + black, inset: (x: 1mm, y: 0.9mm))
#set table.cell(breakable: false)

#table(
  columns: item-columns,
  table.header(
    repeat: true,
    head[CÓDIGO],
    head[DESCRIÇÃO DO PRODUTO / SERVIÇO],
    head[NCM/SH],
    head[O/CST],
    head[CFOP],
    head[UN],
    head[QUANT.],
    head[V. UNIT.],
    head[V. TOTAL],
    head[V. DESC.],
    head[BC ICMS],
    head[V. ICMS],
    head[V. IPI],
    head[ALÍQ. ICMS],
    head[ALÍQ. IPI],
  ),
  ..for item in d.items {
    (
      item-value(item.code, 0),
      item-cell({
        t(item.description)
        if item.additional_info != none {
          linebreak()
          text(size: 5.2pt, item.additional_info)
        }
        let reform = g(item, "reform")
        if reform != none {
          linebreak()
          text(size: 5.2pt, join((
            if g(reform, "cst") != none { "IBS/CBS CST " + reform.cst + " cClassTrib " + t(g(reform, "classification")) },
            if g(reform, "ibs_cbs_base") != none { "BC R$ " + reform.ibs_cbs_base },
          ), " · "))
          linebreak()
          text(size: 5.2pt, join((
            if g(reform, "ibs_amount") != none { "IBS R$ " + reform.ibs_amount },
            if g(reform, "cbs_amount") != none { "CBS R$ " + reform.cbs_amount },
            if g(reform, "is_amount") != none { "IS R$ " + reform.is_amount },
          ), " · "))
        }
        for trace in item.traceability {
          linebreak()
          text(size: 5.2pt, join(("Lote: " + t(trace.batch), "Qtde: " + t(trace.quantity), if trace.manufactured_on != none { "Fab.: " + trace.manufactured_on }, if trace.expires_on != none { "Val.: " + trace.expires_on }), " "))
        }
      }),
      item-value(item.ncm, 2, align: center),
      item-value(item.tax_situation, 3, align: center),
      item-value(item.cfop, 4, align: center),
      item-value(item.unit, 5, align: center),
      item-value(item.quantity, 6, align: right),
      item-value(item.unit_price, 7, align: right),
      item-value(item.amount, 8, align: right),
      item-value(item.discount_amount, 9, align: right),
      item-value(item.icms_base, 10, align: right),
      item-value(item.icms_amount, 11, align: right),
      item-value(item.ipi_amount, 12, align: right),
      item-value(item.icms_rate, 13, align: right),
      item-value(item.ipi_rate, 14, align: right),
    )
  }
)

// the products area takes the page down to the ISSQN and the additional data, which sit at the
// bottom of the last page: its frame is drawn down to them
#block(width: 100%, height: 1fr, below: 0pt, grid(
  columns: item-columns,
  rows: 100%,
  stroke: (x: 0.4pt + black, bottom: 0.4pt + black),
  ..range(item-columns.len()).map(_ => []),
))

#let issqn = g(d, "issqn")
#let extra = g(d, "additional_info")

#block(width: 100%, breakable: false, inset: (top: 1.6mm), {
  if issqn != none {
    title[Cálculo do ISSQN]
    fields(
      (1fr,) * 4,
      7mm,
      cell("Inscrição municipal", g(issqn, "municipal_registration")),
      cell("Valor total dos serviços", g(issqn, "services_amount"), align: right),
      cell("Base de cálculo do ISSQN", g(issqn, "base"), align: right),
      cell("Valor do ISSQN", g(issqn, "amount"), align: right),
    )
  }

  title[Dados adicionais]
  grid(
    columns: (2fr, 1fr),
    stroke: rule,
    at-least(20mm, block(inset: (x: 1.1mm, y: 0.6mm), {
      text(size: label-size)[INFORMAÇÕES COMPLEMENTARES]
      linebreak()
      text(size: 6.5pt, {
        t(g(extra, "taxpayer"))
        if d.contingency != none {
          linebreak()
          join((if d.contingency.entered_at != none { "Entrada em contingência: " + d.contingency.entered_at }, if d.contingency.reason != none { "Justificativa: " + d.contingency.reason }), " - ")
        }
        if homologation {
          linebreak()
          [NF-e emitida em ambiente de homologação - SEM VALOR FISCAL]
        }
      })
    })),
    at-least(20mm, block(inset: (x: 1.1mm, y: 0.6mm), {
      text(size: label-size)[RESERVADO AO FISCO]
      linebreak()
      text(size: 6.5pt, t(g(extra, "fisco")))
    })),
  )
})
