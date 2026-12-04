## Country-specific look and rules: which side traffic drives on, sign colours and wording,
## road marking colours, units. A region references one style; adding a country means adding a
## preset here (and its regions), not changing the builders.
##
## Only the generic South American preset is used by the first region. The other presets are
## placeholders with the obvious differences filled in; they still need checking against each
## country's real sign and marking rules before a region of that country is built.
class_name CountryStyle
extends RefCounted

var code := "generic"
var display_name := "Generic"
var drive_on_right := true
var speed_unit := "km/h"
var language := "es"
var center_line := Color(0.93, 0.93, 0.9)
var edge_line := Color(0.93, 0.93, 0.9)
var guide_sign := Color(0.06, 0.36, 0.2) ## direction signs (green)
var guide_text := Color(0.95, 0.95, 0.95)
var service_sign := Color(0.08, 0.25, 0.6) ## services (blue)
var warning_sign := Color(0.98, 0.78, 0.05) ## warnings (yellow)
var warning_border := Color(0.05, 0.05, 0.05)
var regulatory_ring := Color(0.8, 0.07, 0.07)
var stop_word := "PARE"
var words := {
	"rest_area": "ÁREA DE DESCANSO",
	"fuel": "COMBUSTIBLE",
	"bridge": "PUENTE",
	"km": "km",
	"trucks": "CAMIONES",
	"parking": "ESTACIONAMIENTO",
}


static func preset(country: String) -> CountryStyle:
	var s := CountryStyle.new()
	match country:
		"CL", "AR", "PE", "BO", "generic_sa":
			s.code = country
			s.display_name = {"CL": "Chile", "AR": "Argentina", "PE": "Perú", "BO": "Bolivia"}.get(country, "Sudamérica (genérico)")
		"BR":
			s.code = "BR"
			s.display_name = "Brasil"
			s.language = "pt"
			s.center_line = Color(0.95, 0.75, 0.1) # yellow centre lines on two-way roads
			s.stop_word = "PARE"
			s.words = {"rest_area": "PONTO DE PARADA", "fuel": "COMBUSTÍVEL", "bridge": "PONTE", "km": "km",
				"trucks": "CAMINHÕES", "parking": "ESTACIONAMENTO"}
		"DE", "FR", "CH", "ES", "IT":
			s.code = country
			s.display_name = {"DE": "Deutschland", "FR": "France", "CH": "Schweiz / Suisse", "ES": "España", "IT": "Italia"}[country]
			s.language = {"DE": "de", "FR": "fr", "CH": "de", "ES": "es", "IT": "it"}[country]
			s.stop_word = "STOP"
			s.warning_sign = Color(0.95, 0.95, 0.95) # European warning triangles: white with red border
			s.warning_border = Color(0.8, 0.07, 0.07)
			s.guide_sign = Color(0.95, 0.8, 0.1) if country == "DE" else Color(0.08, 0.25, 0.6)
			s.guide_text = Color(0.05, 0.05, 0.05) if country == "DE" else Color(0.95, 0.95, 0.95)
		_:
			s.code = "generic_sa"
			s.display_name = "Sudamérica (genérico)"
	return s


func word(key: String) -> String:
	return str(words.get(key, key))
