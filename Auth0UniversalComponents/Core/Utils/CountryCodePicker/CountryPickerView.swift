import SwiftUI

/// A modal picker for selecting a country and its calling code.
///
/// This view displays a searchable list of countries with their flag emojis
/// and calling codes. Users can search by country name or code to quickly find
/// their country.
struct CountryPickerView: View {
    /// Binding to the selected country, updated when user makes a selection
    @Binding var selectedCountry: Country?
    /// Binding to control the visibility of the picker
    @Binding var isPickerVisible: Bool

    /// Store that loads and provides the list of countries
    @StateObject private var store = CountryStore()
    /// Search text entered by the user
    @State private var searchText = ""

    @Environment(\.locale) private var locale
    @Environment(\.auth0Strings) private var strings

    /// The list of countries filtered by the search text.
    ///
    /// Filters by country name (in the screen's language or in English) or calling code, ignoring case and accents,
    /// and sorts by the name the user reads.
    var filteredCountries: [Country] {
        let named = store.countries.map { (country: $0, name: $0.name(in: locale)) }
            .sorted { $0.name.compare($1.name, locale: locale) == .orderedAscending }
        let matching = searchText.isEmpty ? named : named.filter {
            $0.name.range(of: searchText, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) != nil
                || $0.country.name.localizedCaseInsensitiveContains(searchText)
                || $0.country.code.contains(searchText)
        }
        return matching.map(\.country)
    }

    var body: some View {
        NavigationStack {
            List(filteredCountries) { country in
                Button {
                    selectedCountry = country
                    isPickerVisible.toggle()
                } label: {
                    HStack {
                        Text(country.flag)
                            .font(.system(size: 28))

                        Text(country.name(in: locale))
                            .font(.body)

                        Spacer()

                        Text(country.code)
                            .foregroundColor(.secondary)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(strings(.login.countryPicker.title))
            .searchable(text: $searchText)
        }
    }
}
