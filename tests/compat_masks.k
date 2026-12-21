import ktui from "..";

fn main() {
    for i in 8192 {
        let a = ktui::Style { add_modifier: i as u16, sub_modifier: ((i * 97 + 3) % 8192) as u16, .. };
        let b = ktui::Style { add_modifier: ((i * 113 + 1) % 8192) as u16, sub_modifier: ((i * 17 + 7) % 8192) as u16, .. };
        let patch = a.patch(b);
        let removed = a.remove_modifier(b.add_modifier);
        let added = ktui::add_modifier(a, b.sub_modifier);
        print("mask ", i, " ", patch.add_modifier, " ", patch.sub_modifier, " ", removed.add_modifier, " ", removed.sub_modifier,
            " ", added.add_modifier, " ", added.sub_modifier, " ", a.has_modifier(b.add_modifier));
    }
}
