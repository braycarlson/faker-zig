const std = @import("std");

const corpus_module = @import("corpus.zig");
const base = @import("locale/base.zig");
const en = @import("locale/en.zig");
const en_ca = @import("locale/en_ca.zig");
const en_us = @import("locale/en_us.zig");
const la = @import("locale/la.zig");

const assert = std.debug.assert;

const Corpus = corpus_module.Corpus;

pub const Locale = enum {
    en_ca,
    en_us,

    pub fn corpus(locale: Locale) *const Corpus {
        assert(@backingInt(locale) < std.enums.values(Locale).len);

        const result: *const Corpus = switch (locale) {
            .en_ca => &corpus_en_ca,
            .en_us => &corpus_en_us,
        };

        assert(result.given_names.items.len > 0);

        return result;
    }
};

const corpus_en_ca: Corpus = .{
    .address_formats = en_ca.address_formats,
    .address_secondary_formats = en_ca.address_secondary_formats,
    .building_number_formats = en_ca.building_number_formats,
    .buzzwords = base.buzzwords,
    .catch_phrase_words = base.catch_phrase_words,
    .centuries = base.centuries,
    .city_formats = en_ca.city_formats,
    .city_prefixes = en_ca.city_prefixes,
    .city_suffixes = en_ca.city_suffixes,
    .color_names = base.color_names,
    .color_names_safe = base.color_names_safe,
    .company_formats = base.company_formats,
    .company_suffixes = base.company_suffixes,
    .countries = en.countries,
    .country_calling_codes = base.country_calling_codes,
    .country_records = base.country_records,
    .credit_cards = base.credit_cards,
    .currencies = base.currencies,
    .day_names = base.day_names,
    .domain_names_safe = base.domain_names_safe,
    .email_domains_free = base.email_domains_free,
    .family_names = en_us.family_names,
    .file_extensions = base.file_extensions,
    .given_names = en_us.given_names,
    .given_names_female = en_us.given_names_female,
    .given_names_male = en_us.given_names_male,
    .given_names_nonbinary = en_us.given_names_nonbinary,
    .hostname_prefixes = base.hostname_prefixes,
    .http_methods = base.http_methods,
    .isbn_prefixes = en_us.isbn_prefixes,
    .jobs = base.jobs,
    .language_names = base.language_names,
    .license_plate_formats = en_ca.license_plate_formats,
    .military_apo_format = en_ca.military_apo_format,
    .military_dpo_format = en_ca.military_dpo_format,
    .military_ship_prefixes = en_ca.military_ship_prefixes,
    .military_state_codes = en_ca.military_state_codes,
    .mime_types = base.mime_types,
    .month_names = base.month_names,
    .msisdn_formats = base.msisdn_formats,
    .name_formats = en_us.name_formats,
    .name_formats_female = en_us.name_formats_female,
    .name_formats_male = en_us.name_formats_male,
    .name_formats_nonbinary = en_us.name_formats_nonbinary,
    .name_prefixes = en_us.name_prefixes,
    .name_prefixes_female = en_us.name_prefixes_female,
    .name_prefixes_male = en_us.name_prefixes_male,
    .name_prefixes_nonbinary = en_us.name_prefixes_nonbinary,
    .name_suffixes = en_us.name_suffixes,
    .name_suffixes_female = en_us.name_suffixes_female,
    .name_suffixes_male = en_us.name_suffixes_male,
    .name_suffixes_nonbinary = en_us.name_suffixes_nonbinary,
    .phone_number_formats = en_ca.phone_number_formats,
    .postcode = en_ca.postcode,
    .price_formats = en_ca.price_formats,
    .price_prefix = en_ca.price_prefix,
    .region_codes = en_ca.region_codes,
    .regions = en_ca.regions,
    .ssn = en_ca.ssn,
    .street_address_formats = en_ca.street_address_formats,
    .street_name_formats = en_ca.street_name_formats,
    .street_suffixes = en_ca.street_suffixes,
    .top_level_domains = base.top_level_domains,
    .uri_extensions = base.uri_extensions,
    .uri_pages = base.uri_pages,
    .uri_paths = base.uri_paths,
    .url_formats = base.url_formats,
    .user_name_formats = base.user_name_formats,
    .words = la.words,
    .words_slug = en_us.words,
};

const corpus_en_us: Corpus = .{
    .address_formats = en_us.address_formats,
    .address_secondary_formats = en_us.address_secondary_formats,
    .building_number_formats = en_us.building_number_formats,
    .buzzwords = base.buzzwords,
    .catch_phrase_words = base.catch_phrase_words,
    .centuries = base.centuries,
    .city_formats = en_us.city_formats,
    .city_prefixes = en_us.city_prefixes,
    .city_suffixes = en_us.city_suffixes,
    .color_names = base.color_names,
    .color_names_safe = base.color_names_safe,
    .company_formats = base.company_formats,
    .company_suffixes = base.company_suffixes,
    .countries = en.countries,
    .country_calling_codes = base.country_calling_codes,
    .country_records = base.country_records,
    .credit_cards = base.credit_cards,
    .currencies = base.currencies,
    .day_names = base.day_names,
    .domain_names_safe = base.domain_names_safe,
    .email_domains_free = base.email_domains_free,
    .family_names = en_us.family_names,
    .file_extensions = base.file_extensions,
    .given_names = en_us.given_names,
    .given_names_female = en_us.given_names_female,
    .given_names_male = en_us.given_names_male,
    .given_names_nonbinary = en_us.given_names_nonbinary,
    .hostname_prefixes = base.hostname_prefixes,
    .http_methods = base.http_methods,
    .isbn_prefixes = en_us.isbn_prefixes,
    .jobs = base.jobs,
    .language_names = base.language_names,
    .license_plate_formats = en_us.license_plate_formats,
    .military_apo_format = en_us.military_apo_format,
    .military_dpo_format = en_us.military_dpo_format,
    .military_ship_prefixes = en_us.military_ship_prefixes,
    .military_state_codes = en_us.military_state_codes,
    .mime_types = base.mime_types,
    .month_names = base.month_names,
    .msisdn_formats = base.msisdn_formats,
    .name_formats = en_us.name_formats,
    .name_formats_female = en_us.name_formats_female,
    .name_formats_male = en_us.name_formats_male,
    .name_formats_nonbinary = en_us.name_formats_nonbinary,
    .name_prefixes = en_us.name_prefixes,
    .name_prefixes_female = en_us.name_prefixes_female,
    .name_prefixes_male = en_us.name_prefixes_male,
    .name_prefixes_nonbinary = en_us.name_prefixes_nonbinary,
    .name_suffixes = en_us.name_suffixes,
    .name_suffixes_female = en_us.name_suffixes_female,
    .name_suffixes_male = en_us.name_suffixes_male,
    .name_suffixes_nonbinary = en_us.name_suffixes_nonbinary,
    .phone_number_formats = en_us.phone_number_formats,
    .postcode = en_us.postcode,
    .price_formats = en_us.price_formats,
    .price_prefix = en_us.price_prefix,
    .region_codes = en_us.region_codes,
    .regions = en_us.regions,
    .ssn = en_us.ssn,
    .street_address_formats = en_us.street_address_formats,
    .street_name_formats = en_us.street_name_formats,
    .street_suffixes = en_us.street_suffixes,
    .top_level_domains = base.top_level_domains,
    .uri_extensions = base.uri_extensions,
    .uri_pages = base.uri_pages,
    .uri_paths = base.uri_paths,
    .url_formats = base.url_formats,
    .user_name_formats = base.user_name_formats,
    .words = en_us.words,
    .words_slug = en_us.words,
};

comptime {
    Corpus.validate(&corpus_en_ca);
    Corpus.validate(&corpus_en_us);
}
