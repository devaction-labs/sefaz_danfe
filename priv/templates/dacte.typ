// DACTE of the CT-e (model 57) and DACTE OS of the CT-e OS (model 67), portrait, road modal: MOC.
//
// A static template: the data comes as `data.json` (`dacte`: SefazDanfe.Cte.Data, `barcode`: the
// bars of the Code 128C of the access key), never as markup, so nothing in it can be read as Typst.

#let doc = json("data.json")
#let d = doc.dacte
#let bars = doc.barcode.bars
#let module = 0.27mm
#let homologation = d.homologation

// the emitter's logo: a virtual file read as bytes, drawn in a fixed box (never part of the markup)
#let logo = doc.at("logo", default: none)
#let logo-image(width, height) = image(read("logo", encoding: none), format: logo, width: width, height: height, fit: "contain")

// DACTE manual (MOC 3.00a, Anexo II, 2.18.2): the contingency notice of the FS-DA (tpEmis 5) and its second
// barcode "DADOS DO CT-E" (campo 1 below the access key, campo 2 in the protocol box). The manuals define no
// text for the EPEC (4), and the SVC (7, 8) and the offline (2) print as normal; the dhCont / xJust line of
// the observations prints in every contingency.
#let notice = if d.emission_type == 5 {
  "DACTE EM CONTINGÊNCIA - IMPRESSO EM DECORRÊNCIA DE PROBLEMAS TÉCNICOS"
} else { none }
#let code = d.at("contingency_code", default: none)
#let code-bars = doc.at("contingency_barcode", default: none)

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

#let rule = 0.5pt + black
#let label-size = 4.8pt
#let value-size = 7.5pt

#let cell(label, value, size: value-size, align: left, weight: "bold") = block(
  width: 100%,
  height: 100%,
  inset: (x: 1.1mm, y: 0.7mm),
  {
    set std.align(align)
    text(size: label-size, upper(label))
    linebreak()
    text(size: size, weight: weight, t(value))
  },
)

#let title(body) = block(
  above: 1.8mm,
  below: 0.5mm,
  text(size: 5.8pt, weight: "bold", upper(body)),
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
  title: d.title + " " + d.access_key,
  author: t(g(d, "emitter", "name")),
  keywords: (d.title, if d.model == 67 { "CT-e OS" } else { "CT-e" }, d.access_key) + (if homologation { ("SEM VALOR FISCAL",) } else { () }),
)
#set page(paper: "a4", margin: (x: 5mm, y: 5mm))
#set text(font: "IBM Plex Sans", size: 7pt, lang: "pt", region: "br", hyphenate: false)
#set par(leading: 0.35em, spacing: 0pt, justify: false)

// ---------------------------------------------------------------------------------------------
// header

#let barcode() = {
  let modules = doc.barcode.modules
  block(width: (modules + 20) * module, height: 12mm, breakable: false, {
    for bar in bars {
      place(top + left, dx: (bar.at(0) + 10) * module, rect(width: bar.at(1) * module, height: 100%, fill: black, stroke: none))
    }
  })
}

#let code-barcode() = {
  let modules = code-bars.modules
  block(width: (modules + 20) * module, height: 8mm, breakable: false, {
    for bar in code-bars.bars {
      place(top + left, dx: (bar.at(0) + 10) * module, rect(width: bar.at(1) * module, height: 100%, fill: black, stroke: none))
    }
  })
}

#let party-block(label, party, width: 100%) = block(width: width, height: 100%, inset: (x: 1.1mm, y: 0.7mm), {
  text(size: label-size, upper(label))
  linebreak()
  if party == none {
    text(size: value-size, weight: "bold", "")
  } else {
    text(size: value-size, weight: "bold", t(party.name))
    linebreak()
    text(size: 6.5pt, join((party.address, party.city, if party.zip != none { "CEP " + party.zip }), " - "))
    linebreak()
    text(size: 6.5pt, join((if party.tax_id != none { "CNPJ/CPF: " + party.tax_id }, if party.state_registration != none { "IE: " + party.state_registration }, if party.phone != none { "Fone: " + party.phone }), "   "))
  }
})

#let header() = {
  let emitter = g(d, "emitter")
  if homologation {
    block(width: 100%, height: 5mm, fill: rgb("#333333"), align(center + horizon, text(size: 7.5pt, weight: "bold", fill: white, "AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL")))
  }
  if notice != none {
    block(width: 100%, height: 5mm, fill: rgb("#8a4b00"), align(center + horizon, text(size: 6.8pt, weight: "bold", fill: white, notice)))
  }
  grid(
    columns: (80mm, 36mm, 84mm),
    rows: 34mm,
    stroke: rule,
    // emitter
    block(width: 100%, height: 100%, inset: 1.5mm, {
      let identity = align(center + horizon, {
        text(size: 9.5pt, weight: "bold", t(g(emitter, "name")))
        linebreak()
        set text(size: 7pt)
        t(g(emitter, "address"))
        linebreak()
        join((g(emitter, "city"), if g(emitter, "zip") != none { "CEP " + g(emitter, "zip") }), " - ")
        linebreak()
        join((if g(emitter, "tax_id") != none { "CNPJ: " + g(emitter, "tax_id") }, if g(emitter, "state_registration") != none { "IE: " + g(emitter, "state_registration") }), "   ")
        if g(emitter, "phone") != none {
          linebreak()
          [Fone: #g(emitter, "phone")]
        }
      })
      if logo == none { identity } else {
        grid(columns: (24mm, 1fr), column-gutter: 1.5mm, rows: 100%, align(center + horizon, logo-image(24mm, 24mm)), identity)
      }
    }),
    // DACTE
    block(width: 100%, height: 100%, inset: 1.2mm, align(center + horizon, {
      text(size: 13pt, weight: "bold", d.title)
      linebreak()
      text(size: 5.2pt, d.subtitle)
      v(1mm)
      text(size: 6.5pt)[Modal #d.modal]
      v(1mm)
      text(size: 7.5pt, weight: "bold")[Nº #d.number]
      linebreak()
      text(size: 7.5pt, weight: "bold")[Série #d.series]
    })),
    // barcode and key
    block(width: 100%, height: 100%, inset: (x: 0.5mm, y: 1mm), {
      align(center, barcode())
      v(0.8mm)
      block(width: 100%, inset: (x: 1mm), {
        block(width: 100%, below: 0.6mm, text(size: label-size)[CHAVE DE ACESSO])
        block(width: 100%, align(center, text(size: 7pt, weight: "bold", t(d.access_key_formatted))))
      })
      v(0.6mm)
      if code != none and code-bars != none {
        align(center, code-barcode())
      } else {
        block(width: 100%, align(center, text(size: 5.5pt)[Consulta de autenticidade no portal nacional do CT-e \ www.cte.fazenda.gov.br/portal ou no site da Sefaz Autorizadora]))
      }
    }),
  )
  fields(
    (1fr, 1fr, 1fr),
    9mm,
    cell("CFOP - Natureza da prestação", join((d.cfop, d.operation_nature), " - ")),
    cell("Tipo do serviço", d.service_type),
    if code != none {
      cell("Dados do CT-e", code.formatted, size: 6.2pt, align: center)
    } else {
      cell("Protocolo de autorização de uso", g(d, "protocol", "text"), align: center)
    },
  )
  fields(
    (1fr, 1fr, 1fr),
    9mm,
    cell("Data e hora de emissão", d.issued_at),
    cell("Início da prestação", d.origin),
    cell("Término da prestação", d.destination),
  )
}

// ---------------------------------------------------------------------------------------------
// body

#header()

#title("Partes do serviço")
#grid(
  columns: (1fr, 1fr),
  rows: 17mm,
  stroke: rule,
  party-block("Tomador do serviço", g(d, "taker")),
  party-block("Remetente", g(d, "sender")),
  ..(if d.model == 57 { (party-block("Destinatário", g(d, "recipient")), party-block("Expedidor", g(d, "dispatcher"))) } else { () }),
  ..(if d.model == 57 and g(d, "receiver") != none { (party-block("Recebedor", g(d, "receiver")),) } else { () }),
)

#let amounts = g(d, "amounts")
#title("Componentes do valor da prestação do serviço")
#fields(
  (1fr, 1fr),
  9mm,
  cell("Valor total do serviço", g(amounts, "total"), align: right),
  cell("Valor a receber", g(amounts, "receivable"), align: right),
)
#if amounts != none and amounts.components.len() > 0 {
  table(
    columns: (1fr, 40mm),
    stroke: rule,
    inset: (x: 1.1mm, y: 0.8mm),
    align: (left, right),
    table.header(text(size: label-size, weight: "bold")[NOME], text(size: label-size, weight: "bold")[VALOR]),
    ..amounts.components.map(c => (t(c.name), t(c.amount))).flatten(),
  )
}

#let icms = g(d, "icms")
#title("Informações relativas ao imposto")
#fields(
  (2fr, 1fr, 1fr, 1fr),
  9mm,
  cell("Classificação tributária do serviço", g(icms, "label")),
  cell("Base de cálculo", g(icms, "base"), align: right),
  cell("Alíquota ICMS (%)", g(icms, "rate"), align: right),
  cell("Valor do ICMS", g(icms, "amount"), align: right),
)

#let reform = g(d, "reform")
#if reform != none {
  title("Informações da reforma tributária (IBS/CBS)")
  fields(
    (0.7fr, 1fr, 1fr, 1fr, 1fr, 1.2fr),
    9mm,
    cell("CST", g(reform, "cst")),
    cell("cClassTrib", g(reform, "classification")),
    cell("Base de cálculo IBS/CBS", g(reform, "base"), align: right),
    cell("Valor do IBS", g(reform, "ibs_amount"), align: right),
    cell("Valor da CBS", g(reform, "cbs_amount"), align: right),
    cell("Valor total do documento", g(reform, "document_amount"), align: right),
  )
}

#if d.model == 57 {
  let cargo = g(d, "cargo")
  title("Informações da carga")
  fields(
    (1fr, 1fr, 1fr),
    9mm,
    cell("Produto predominante", g(cargo, "predominant_product")),
    cell("Outras características", g(cargo, "other_characteristics")),
    cell("Valor total da carga", g(cargo, "value"), align: right),
  )
  if cargo != none and cargo.quantities.len() > 0 {
    table(
      columns: (1fr, 1fr, 1fr),
      stroke: rule,
      inset: (x: 1.1mm, y: 0.8mm),
      table.header(text(size: label-size, weight: "bold")[TIPO DA MEDIDA], text(size: label-size, weight: "bold")[UNIDADE], text(size: label-size, weight: "bold")[QUANTIDADE]),
      ..cargo.quantities.map(q => (t(q.measure), t(q.unit), t(q.quantity))).flatten(),
    )
  }
  title("Documentos originários")
  if cargo != none and cargo.documents.len() > 0 {
    table(
      columns: (20mm, 1fr),
      stroke: rule,
      inset: (x: 1.1mm, y: 0.8mm),
      table.header(text(size: label-size, weight: "bold")[TIPO], text(size: label-size, weight: "bold")[CHAVE DE ACESSO]),
      ..cargo.documents.map(x => (t(x.type), t(x.key))).flatten(),
    )
  }
} else {
  let service = g(d, "service")
  title("Informações do serviço")
  fields(
    (2fr, 1fr),
    9mm,
    cell("Descrição do serviço prestado", g(service, "description")),
    cell("Quantidade", g(service, "quantity"), align: right),
  )
  if service != none and service.documents.len() > 0 {
    table(
      columns: (20mm, 1fr, 30mm),
      stroke: rule,
      inset: (x: 1.1mm, y: 0.8mm),
      table.header(text(size: label-size, weight: "bold")[TIPO], text(size: label-size, weight: "bold")[CHAVE OU NÚMERO], text(size: label-size, weight: "bold")[EMISSÃO]),
      ..service.documents.map(x => (t(x.type), t(x.key), t(x.at("issued_on", default: none)))).flatten(),
    )
  }
}

#let modal = g(d, "modal_data")
#title("Informações do modal rodoviário")
#if d.model == 57 {
  fields((1fr,), 9mm, cell("RNTRC da empresa", g(modal, "rntrc")))
} else {
  fields(
    (1fr, 1fr, 1fr, 1fr),
    9mm,
    cell("Termo de autorização de fretamento", g(modal, "charter_authorization")),
    cell("Registro estadual", g(modal, "state_registration_number")),
    cell("Placa do veículo", g(modal, "plate")),
    cell("UF do veículo", g(modal, "vehicle_state")),
  )
}

#let info = g(d, "additional_info")
#title("Observações")
#at-least(14mm, block(width: 100%, stroke: rule, inset: (x: 1.3mm, y: 1mm), {
  if info != none {
    t(info.observations)
    for field in info.fields {
      linebreak()
      [#t(field.name): #t(field.text)]
    }
  }
  if d.contingency != none {
    linebreak()
    join((if d.contingency.entered_at != none { "Entrada em contingência: " + d.contingency.entered_at }, if d.contingency.reason != none { "Justificativa: " + d.contingency.reason }), " - ")
  }
}))
