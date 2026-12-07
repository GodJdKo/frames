/** The rows of rectangles that make up a window with rounded corners. */
export function roundedShape(width: number, height: number, radius: number) {
  const rects = [{ x: 0, y: radius, width, height: height - 2 * radius }]
  for (let y = 0; y < radius; y++) {
    const inset = Math.round(radius - Math.sqrt(radius * radius - (radius - y - 0.5) ** 2))
    for (const top of [y, height - 1 - y]) rects.push({ x: inset, y: top, width: width - 2 * inset, height: 1 })
  }
  return rects
}
