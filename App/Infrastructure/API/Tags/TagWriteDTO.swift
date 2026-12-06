/// The body of `POST /api/v1/tags` and `PATCH /api/v1/tags/{id}`. The colour
/// is left out: the server assigns one, and keeps it on a rename.
struct TagWriteDTO: Encodable {
  var tag: Fields

  struct Fields: Encodable {
    var name: String
  }
}
