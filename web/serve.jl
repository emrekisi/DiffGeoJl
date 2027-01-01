# Start the local web calculator from the folder of the package:
#
#   julia --startup-file=no --project=web web/serve.jl [options]
#
#   --port=8722           the port on this computer. 0 takes any free one
#   --workers=2           calculation processes, 1 to 8. Each one needs about 1 GB
#   --time-limit=60       seconds for one calculation
#   --memory-limit=3000   megabytes for one process
#   --open                open the page in the browser
println("Loading the calculator of DiffGeoJl. The first start compiles the packages, which takes some minutes.")
using DiffGeoJlWeb
DiffGeoJlWeb.main(ARGS)
