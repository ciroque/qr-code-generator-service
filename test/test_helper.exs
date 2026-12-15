# Scan tests decode real images with rsvg-convert, zbarimg and ImageMagick;
# they run only where all three are installed.
exclude = if QrCodeGenSvc.Scanner.available?(), do: [], else: [:scan]
ExUnit.start(exclude: exclude)
