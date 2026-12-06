/// The body of `POST /api/v1/categories`. Colour, icon and parent are left
/// out, so the server uses its defaults.
struct CategoryCreateRequestDTO: Encodable {
  var category: Fields

  struct Fields: Encodable {
    var name: String
  }
}
