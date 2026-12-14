// Run in Fiji: Plugins > Macros > Run...; select one FOV output directory.
// Opens native-grid TIFF stacks; no modification of source data.
dir = getDirectory("Choose a FOV output folder");
if (!File.exists(dir+"Binary.tif")) exit("Binary.tif not found. Select a FOV folder.");
if (File.exists(dir+"Denoised.tif")) open(dir+"Denoised.tif");
open(dir+"Binary.tif");
if (File.exists(dir+"Recognition.tif")) open(dir+"Recognition.tif");
run("Tile");
run("Synchronize Windows");
showMessage("Review", "In Synchronize Windows select these stacks only and enable Sync z-Slices.\nScroll any stack to inspect matching pages. See Frame_Index.csv for stage Z and frame number.\nGreen: used; orange: frame flagged; blue: not used in final result; yellow X: geometry failed.");
