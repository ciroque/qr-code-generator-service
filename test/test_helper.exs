# Scan tests decode real images with rsvg-convert and zbarimg; they run
# only where both are installed.
exclude = if QrCodeGenSvc.Scanner.available?(), do: [], else: [:scan]
ExUnit.start(exclude: exclude)
