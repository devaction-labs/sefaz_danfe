// DAMDFE of the MDF-e (model 58), portrait: MOC Anexo II, road modal.
//
// A static template: the data comes as `data.json` (`damdfe`: SefazDanfe.Mdfe.Data, `barcode`: the
// bars of the Code 128C of the access key, `qr`: the runs of dark modules of the QR code, or none), never as markup, so nothing in it can be read as Typst.

#let doc = json("data.json")
#let d = doc.damdfe
#let bars = doc.barcode.bars
#let qr = doc.at("qr", default: none)
#let module = 0.22mm

#let closed = d.closed
#let homologation = d.homologation

// the emitter's logo: a virtual file read as bytes, drawn in a fixed box (never part of the markup)
#let logo = doc.at("logo", default: none)
#let logo-image(width, height) = image(read("logo", encoding: none), format: logo, width: width, height: height, fit: "contain")

// DAMDFE manual: the contingency notice for tpEmis 2
#let notice = if d.emission_type == 2 { "DAMDFE EM CONTINGÊNCIA - IMPRESSO EM DECORRÊNCIA DE PROBLEMAS TÉCNICOS" } else { none }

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

// ---------------------------------------------------------------------------------------------
// document

#set document(
  title: "DAMDFE " + d.access_key,
  author: t(g(d, "emitter", "name")),
  keywords: ("DAMDFE", "MDF-e", d.access_key) + (if closed { ("ENCERRADO",) } else { () }) + (if homologation { ("SEM VALOR FISCAL",) } else { () }),
)
#set text(font: "IBM Plex Sans", size: 7pt, lang: "pt", region: "br", hyphenate: false)
#set par(leading: 0.35em, spacing: 0pt, justify: false)

#let banner-height = (if closed or homologation { 5mm } else { 0mm }) + (if notice != none { 5mm } else { 0mm })
#let header-height = banner-height + 30mm + 9mm
#let top-margin = 5mm + header-height + 1.5mm

// ---------------------------------------------------------------------------------------------
// the header block, on every page

#let barcode() = {
  let modules = doc.barcode.modules
  block(width: (modules + 20) * module, height: 12mm, breakable: false, {
    for bar in bars {
      place(top + left, dx: (bar.at(0) + 10) * module, rect(width: bar.at(1) * module, height: 100%, fill: black, stroke: none))
    }
  })
}

#let header-block() = {
  let emitter = g(d, "emitter")
  let banner = ()
  if closed { banner.push("MDF-e ENCERRADO") }
  if homologation { banner.push("AMBIENTE DE HOMOLOGAÇÃO - SEM VALOR FISCAL") }

  block(width: 100%, height: header-height, breakable: false, {
    if banner.len() > 0 {
      block(width: 100%, height: 5mm, fill: if closed { rgb("#1b5e20") } else { rgb("#333333") }, align(center + horizon, text(size: 7.5pt, weight: "bold", fill: white, banner.join(" · "))))
    }
    if notice != none {
      block(width: 100%, height: 5mm, fill: rgb("#8a4b00"), align(center + horizon, text(size: 6.8pt, weight: "bold", fill: white, notice)))
    }
    grid(
      columns: (64mm, 32mm, 68mm, 36mm),
      rows: 30mm,
      stroke: rule,
      // emitter
      block(width: 100%, height: 100%, inset: 1.5mm, {
        let identity = align(center + horizon, {
          text(size: 9.5pt, weight: "bold", t(g(emitter, "name")))
          linebreak()
          set text(size: 7pt)
          t(g(emitter, "street"))
          linebreak()
          join((g(emitter, "district"), if g(emitter, "zip") != none { "CEP " + g(emitter, "zip") }), " - ")
          linebreak()
          join((g(emitter, "city"), g(emitter, "state")), " - ")
          if g(emitter, "phone") != none {
            linebreak()
            [Fone: #g(emitter, "phone")]
          }
          linebreak()
          [CNPJ: #t(g(emitter, "tax_id"))]
          if g(emitter, "state_registration") != none {
            [ · IE: #g(emitter, "state_registration")]
          }
        })
        if logo == none { identity } else {
          grid(columns: (14mm, 1fr), column-gutter: 1mm, rows: 100%, align(center + horizon, logo-image(14mm, 14mm)), identity)
        }
      }),
      // DAMDFE
      block(width: 100%, height: 100%, inset: 1.2mm, align(center, {
        text(size: 13pt, weight: "bold")[DAMDFE]
        linebreak()
        text(size: 5.8pt)[Documento Auxiliar do Manifesto Eletrônico de Documentos Fiscais]
        v(1.5mm)
        text(size: 7.5pt, weight: "bold")[Modelo #t(d.model) · Série #t(d.series)]
        linebreak()
        text(size: 7.5pt, weight: "bold")[Nº #t(d.number)]
        linebreak()
        text(size: 6.5pt)[#t(d.issued_at)]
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
        block(width: 100%, align(center, text(size: 5.5pt)[Consulta pela chave de acesso no portal nacional do MDF-e \ dfe-portal.svrs.rs.gov.br/mdfe]))
      }),
      // QR code (infMDFeSupl): the runs of dark modules, 26 mm wide in the 30 mm row
      block(width: 100%, height: 100%, inset: (x: 5mm, y: 2mm), if qr != none {
        let size = 26mm
        let unit = size / qr.size
        for run in qr.runs {
          place(top + left, dx: run.at(1) * unit, dy: run.at(0) * unit, rect(width: run.at(2) * unit + 0.02mm, height: unit + 0.02mm, fill: black, stroke: none))
        }
      }),
    )
    fields(
      (116mm, 84mm),
      9mm,
      cell("Tipo do emitente", g(d, "emitter_type")),
      cell("Protocolo de autorização de uso", g(d, "protocol", "text"), align: center),
    )
  })
}

#set page(
  paper: "a4",
  margin: (top: top-margin, bottom: 8mm, x: 5mm),
  header-ascent: 0pt,
  header: place(top + left, dy: 5mm, header-block()),
  background: {
    if closed {
      place(center + horizon, dy: if homologation { -35mm } else { 0mm }, rotate(-38deg, text(size: 78pt, weight: "bold", fill: rgb("#1b5e20").transparentize(85%), "ENCERRADO")))
    }
    if homologation {
      place(center + horizon, dy: if closed { 35mm } else { 0mm }, rotate(-38deg, text(size: 50pt, weight: "bold", fill: rgb("#555555").transparentize(80%), "SEM VALOR FISCAL")))
    }
  },
)

// ---------------------------------------------------------------------------------------------
// the trip

#title[Viagem]
#fields(
  (50mm, 50mm, 50mm, 50mm),
  8mm,
  cell("UF de início", d.start_state, align: center),
  cell("UF de fim", d.end_state, align: center),
  cell("Início previsto da viagem", d.planned_trip_start_at, align: center),
  cell("Municípios de carregamento", join(d.loading_municipalities, ", ")),
)

// ---------------------------------------------------------------------------------------------
// the cargo

#let cargo = g(d, "cargo")

#title[Carga]
#fields(
  (60mm, 56mm, 42mm, 42mm),
  8mm,
  cell("Produto predominante", g(cargo, "predominant_product")),
  cell("Tipo da carga", g(cargo, "type")),
  cell("Peso bruto total (" + t(g(cargo, "unit")) + ")", g(cargo, "quantity"), align: right),
  cell("Valor total da carga (R\$)", g(cargo, "total_value"), align: right),
)
#fields(
  (100mm, 100mm),
  8mm,
  cell("Quantidade de NF-e", g(cargo, "nfe_count"), align: center),
  cell("Quantidade de CT-e", g(cargo, "cte_count"), align: center),
)

// ---------------------------------------------------------------------------------------------
// the road modal

#let road = g(d, "road")
#let vehicle = g(road, "vehicle")

#title[Modal rodoviário]
#fields(
  (40mm, 40mm, 40mm, 40mm, 40mm),
  8mm,
  cell("RNTRC", g(road, "rntrc"), align: center),
  cell("Placa", g(vehicle, "plate"), align: center),
  cell("RENAVAM", g(vehicle, "renavam"), align: center),
  cell("Tara (kg)", g(vehicle, "tare_weight"), align: center),
  cell("UF do veículo", g(vehicle, "state"), align: center),
)

#title[Condutores]
#grid(
  columns: (60mm, 140mm),
  stroke: rule,
  inset: (x: 1.1mm, y: 0.8mm),
  text(size: label-size, weight: "bold")[CPF],
  text(size: label-size, weight: "bold")[NOME],
  ..for driver in g(road, "drivers") {
    (text(size: 7pt, t(driver.cpf)), text(size: 7pt, t(driver.name)))
  },
)

// ---------------------------------------------------------------------------------------------
// the documents, by unloading municipality

#title[Documentos fiscais por município de descarga]
#for group in d.documents {
  block(breakable: true, width: 100%, stroke: rule, inset: (x: 1.1mm, y: 0.8mm), {
    text(size: 7pt, weight: "bold", join((t(group.city), if group.city_code != none { "(" + group.city_code + ")" }), " "))
    for key in group.nfe_keys {
      linebreak()
      text(size: 6.5pt)[NF-e #key]
    }
    for key in group.cte_keys {
      linebreak()
      text(size: 6.5pt)[CT-e #key]
    }
  })
}

// ---------------------------------------------------------------------------------------------
// additional data

#title[Observações]
#block(width: 100%, stroke: rule, inset: (x: 1.1mm, y: 0.8mm), height: auto, {
  text(size: 6.5pt, {
    t(d.additional_info)
    if homologation {
      linebreak()
      [MDF-e emitido em ambiente de homologação - SEM VALOR FISCAL]
    }
    if notice != none and d.contingency != none {
      linebreak()
      join((if d.contingency.entered_at != none { "Entrada em contingência: " + d.contingency.entered_at }, if d.contingency.reason != none { "Justificativa: " + d.contingency.reason }), " - ")
    }
  })
})
