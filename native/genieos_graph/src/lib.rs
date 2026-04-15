mod atoms {
    rustler::atoms! {
        ok,
    }
}

#[rustler::nif]
fn ping() -> rustler::Atom {
    atoms::ok()
}

rustler::init!("Elixir.Genieos.Graph.Native");
