# Plane figures as vector graphics or as images. CairoMakie has no depth test, so
# `save_figure` never sends it a figure in space.
module DiffGeoJlCairoMakieExt

import DiffGeoJl, CairoMakie
using DiffGeoJl: FigureDescription
const Makie = CairoMakie.Makie
const POINTS = 0.75                 # points for each unit of the size of a figure

DiffGeoJl.loaded(::Val{:CairoMakie}) = true
function DiffGeoJl.write_image(::Val{:CairoMakie}, path, f::FigureDescription, scale)
    format = lowercase(splitext(path)[2])[2:end]
    settings = format == "png" ? (; px_per_unit=scale) : (; pt_per_unit=POINTS)
    Makie.save(path, DiffGeoJl.render(f); backend=CairoMakie, settings...)
    Dict{String,Any}("format" => format, "size" => collect(f.size), "Makie" => string(pkgversion(Makie)), "backend" => "CairoMakie $(pkgversion(CairoMakie))",
        (format == "png" ? "pixels_per_unit" => Float64(scale) : "points_per_unit" => POINTS), "depth_test" => false)
end

end
